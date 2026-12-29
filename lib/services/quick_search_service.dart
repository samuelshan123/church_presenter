import 'package:flutter/foundation.dart';

import '../db/database_helper.dart';
import '../db/models/bible_book.dart';
import '../db/models/bible_verse.dart';
import '../db/models/song.dart';
import '../db/title_search.dart';
import '../models/bible_language.dart';
import '../utils/bible_reference.dart';
import 'bible_service.dart';

typedef FoundVerse = ({BibleBook book, BibleVerse verse});

/// A whole book, or one chapter of it.
typedef FoundPlace = ({BibleBook book, int? chapter});

/// One of the user's own songs has [song]. A synced one has [remoteId], and its
/// lyrics are read when it is opened.
typedef FoundSong = ({String title, Song? song, String? remoteId});

/// One or the other.
typedef RecentItem = ({FoundVerse? verse, FoundSong? song});

class QuickSearchResults {
  /// What was searched for, which the user may have added to since.
  final String query;
  final List<FoundVerse> verses;
  final List<FoundPlace> places;
  final List<FoundSong> songs;

  /// Nothing matched, so [songs] are the ones that sound most like it.
  final bool songsAreClose;

  const QuickSearchResults(
    this.query, {
    this.verses = const [],
    this.places = const [],
    this.songs = const [],
    this.songsAreClose = false,
  });

  bool get isEmpty => verses.isEmpty && places.isEmpty && songs.isEmpty;
}

/// Finds songs and Bible verses for the search box on the home screen.
class QuickSearchService {
  QuickSearchService({required BibleService bibleService})
    : _bible = bibleService;

  static const int _maxBooks = 3;
  static const int _maxSyncedSongs = 30;

  final BibleService _bible;
  final DatabaseHelper _db = DatabaseHelper.instance;

  Future<QuickSearchResults> search(
    String query,
    BibleLanguage language,
  ) async {
    final text = query.trim();
    if (text.isEmpty) return QuickSearchResults(text);

    final verses = <FoundVerse>[];
    final places = <FoundPlace>[];
    if (parseBibleReference(text) case (
      :final book,
      :final chapter,
      :final verse,
    )) {
      final books = matchBibleBooks(await _bible.loadBooks(), book);
      for (final book in books.take(_maxBooks)) {
        if (chapter == null) {
          places.add((book: book, chapter: null));
          continue;
        }
        final all = await _bible.getVerses(
          book.english,
          chapter,
          language: language,
        );
        if (all.isEmpty) continue;
        final wanted = all.where((v) => v.verseNumber == verse).firstOrNull;
        if (wanted != null) {
          verses.add((book: book, verse: wanted));
        } else {
          places.add((book: book, chapter: chapter));
        }
      }
    }

    var songs = await _findSongs(TitleSearch(text));
    var songsAreClose = false;
    if (songs.isEmpty && verses.isEmpty && places.isEmpty) {
      if (TitleSearch.close(text) case final close?) {
        songs = await _findSongs(close);
        songsAreClose = songs.isNotEmpty;
      }
    }
    return QuickSearchResults(
      text,
      verses: verses,
      places: places,
      songs: songs,
      songsAreClose: songsAreClose,
    );
  }

  Future<List<FoundSong>> _findSongs(TitleSearch search) async {
    final own = await _read(() => _db.searchSongs(search)) ?? [];
    final synced =
        await _read(
          () => _db.searchSyncedSongTitles(search, limit: _maxSyncedSongs),
        ) ??
        [];
    // Adding a synced song to a list makes a copy among the user's own songs.
    final ownTitles = {for (final song in own) song.title};
    return [
      for (final song in own) (title: song.title, song: song, remoteId: null),
      for (final song in synced)
        if (!ownTitles.contains(song.title))
          (title: song.title, song: null, remoteId: song.remoteId),
    ];
  }

  /// The song with its lyrics, ready to open.
  Future<Song> load(FoundSong found) async {
    if (found.song case final song?) return song;
    final detail = await _db.getSyncedSongDetailById(found.remoteId!);
    return Song(title: found.title, content: detail?.lyrics ?? '');
  }

  /// The verses and songs the user opened or showed last, each once.
  Future<List<RecentItem>> recentItems(
    BibleLanguage language, {
    int limit = 8,
  }) async {
    final verses = await _read(() => _db.getRecentBibleVerses(limit)) ?? [];
    final songs = await _read(() => _db.getRecentSongs(limit)) ?? [];
    // A synced song and the copy of it in a list are the same song.
    final titles = <String>{};
    final latest = [
      for (final row in verses)
        (time: row['timestamp'] as String, verse: row, song: null),
      for (final song in songs)
        if (titles.add(song.title))
          (time: song.timestamp, verse: null, song: song),
    ]..sort((a, b) => b.time.compareTo(a.time));

    final found = <RecentItem>[];
    for (final (time: _, verse: row, :song) in latest.take(limit)) {
      if (song != null) {
        found.add((
          verse: null,
          song: (title: song.title, song: song.song, remoteId: song.remoteId),
        ));
        continue;
      }
      final book = BibleBook(
        english: row!['bookEnglish'] as String,
        tamil: row['bookTamil'] as String,
      );
      final verses = await _bible.getVerses(
        book.english,
        row['chapter'] as int,
        language: language,
      );
      for (final verse in verses) {
        if (verse.verseNumber == row['verseNumber']) {
          found.add((verse: (book: book, verse: verse), song: null));
        }
      }
    }
    return found;
  }

  Future<void> remember(FoundVerse found) => _read(
    () => _db.insertBibleHistory(
      bookEnglish: found.book.english,
      bookTamil: found.book.tamil,
      chapter: found.verse.chapter,
      verseNumber: found.verse.verseNumber,
    ),
  );

  Future<int?> songCount() => _read(_db.getSyncedSongCount);

  /// Null if the database can't be used, as on Windows and Linux, which sqflite
  /// doesn't support. The Bible still works there without it.
  Future<T?> _read<T>(Future<T> Function() read) async {
    try {
      return await read();
    } catch (e) {
      debugPrint('Could not use the database: $e');
      return null;
    }
  }
}
