import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../utils/tanglish.dart';
import 'models/song.dart';
import 'models/song_list.dart';
import 'models/sync_song_detail.dart';
import 'models/sync_song_index.dart';
import 'title_search.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('church_presenter.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 8,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
      onOpen: _refreshTanglish,
    );
  }

  Future _createDB(Database db, int version) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const integerType = 'INTEGER NOT NULL';

    // Songs table
    await db.execute('''
      CREATE TABLE songs (
        id $idType,
        title $textType,
        content $textType,
        createdAt $textType,
        updatedAt $textType
      )
    ''');

    // Song lists table
    await db.execute('''
      CREATE TABLE song_lists (
        id $idType,
        name $textType,
        createdAt $textType
      )
    ''');

    // Junction table for many-to-many relationship
    await db.execute('''
      CREATE TABLE list_songs (
        id $idType,
        listId $integerType,
        songId $integerType,
        `order` INTEGER DEFAULT 0,
        FOREIGN KEY (listId) REFERENCES song_lists (id) ON DELETE CASCADE,
        FOREIGN KEY (songId) REFERENCES songs (id) ON DELETE CASCADE
      )
    ''');

    // Create default list
    await db.insert('song_lists', {
      'name': 'Favorite Songs',
      'createdAt': DateTime.now().toIso8601String(),
    });

    // Sync tables (version 2)
    await _createSyncTables(db);

    // Bible verse history (version 3, normalized in version 5)
    await _createBibleHistoryTable(db);

    // Version 7
    await _addTanglishColumns(db);

    // Version 8
    await _createSongHistoryTable(db);
  }

  /// Called when an existing database is opened with a higher version number.
  Future _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createSyncTables(db);
    }
    if (oldVersion < 3) {
      await _createBibleHistoryTable(db);
    }
    if (oldVersion < 5) {
      await _ensureBibleHistorySchema(db);
    }
    if (oldVersion < 6) {
      // Luke's Tamil name was misspelt, and each row keeps its own copy.
      await db.update(
        'bible_verse_history',
        {'bookTamil': 'லூக்கா'},
        where: 'bookEnglish = ?',
        whereArgs: ['Luke'],
      );
    }
    if (oldVersion < 7) {
      await _addTanglishColumns(db);
    }
    if (oldVersion < 8) {
      await _createSongHistoryTable(db);
    }
  }

  /// For the [tanglishKey] of each title. `toMap()` fills it in for new songs
  /// and [_refreshTanglish] for the ones already there.
  Future<void> _addTanglishColumns(Database db) async {
    await db.execute('ALTER TABLE songs ADD COLUMN tanglish TEXT');
    await db.execute('ALTER TABLE sync_song_detail ADD COLUMN tanglish TEXT');
  }

  /// Makes every saved [tanglishKey] again if the rules behind them are not the
  /// ones they were made with, or if there are none yet.
  Future<void> _refreshTanglish(Database db) async {
    const versionKey = 'tanglish_version';
    final saved = await db.query(
      'sync_meta',
      where: 'key = ?',
      whereArgs: [versionKey],
    );
    if (saved.isNotEmpty && saved.first['value'] == '$kTanglishVersion') return;

    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final (table, id) in [
        ('songs', 'id'),
        ('sync_song_detail', 'remote_id'),
      ]) {
        final rows = await txn.query(table, columns: [id, 'title']);
        final titles = [for (final row in rows) row['title'] as String];
        // Off the main isolate, as there are thousands.
        final keys = await compute(_tanglishKeys, titles);
        for (final (index, row) in rows.indexed) {
          batch.update(
            table,
            {'tanglish': keys[index]},
            where: '$id = ?',
            whereArgs: [row[id]],
          );
        }
      }
      batch.insert('sync_meta', {
        'key': versionKey,
        'value': '$kTanglishVersion',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await batch.commit(noResult: true);
    });
  }

  static List<String> _tanglishKeys(List<String> titles) => [
    for (final title in titles) tanglishKey(title),
  ];

  /// Creates the three sync-related tables.
  Future<void> _createSyncTables(Database db) async {
    // Master index of remote songs (id + title + bucket number)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_song_index (
        remote_id TEXT PRIMARY KEY,
        title     TEXT NOT NULL,
        bucket    INTEGER NOT NULL
      )
    ''');

    // Full song detail records fetched from CDN buckets
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_song_detail (
        remote_id TEXT PRIMARY KEY,
        title     TEXT NOT NULL,
        lyrics    TEXT NOT NULL,
        synced_at TEXT NOT NULL
      )
    ''');

    // Key/value store for sync metadata (e.g. last_synced_at)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_meta (
        key   TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  // ==================== SONG OPERATIONS ====================

  Future<Song> createSong(Song song) async {
    final db = await database;
    final id = await db.insert('songs', song.toMap());
    return song.copyWith(id: id);
  }

  Future<Song?> readSong(int id) async {
    final db = await database;
    final maps = await db.query('songs', where: 'id = ?', whereArgs: [id]);

    if (maps.isNotEmpty) {
      return Song.fromMap(maps.first);
    }
    return null;
  }

  Future<List<Song>> readAllSongs() async {
    final db = await database;
    const orderBy = 'createdAt DESC';
    final result = await db.query('songs', orderBy: orderBy);
    return result.map((json) => Song.fromMap(json)).toList();
  }

  Future<int> updateSong(Song song) async {
    final db = await database;
    return db.update(
      'songs',
      song.copyWith(updatedAt: DateTime.now()).toMap(),
      where: 'id = ?',
      whereArgs: [song.id],
    );
  }

  Future<int> deleteSong(int id) async {
    final db = await database;
    return await db.delete('songs', where: 'id = ?', whereArgs: [id]);
  }

  /// Creates [song] and, if [listId] is non-null, adds it to that list in
  /// the same call — used by every "save song" flow that offers an optional
  /// destination list.
  Future<Song> createSongAndOptionallyAddToList(Song song, int? listId) async {
    final created = await createSong(song);
    if (listId != null && created.id != null) {
      await addSongToList(listId, created.id!);
    }
    return created;
  }

  /// Songs with exactly [title] in theirs, to tell if one is saved already.
  Future<List<Song>> searchSongsByTitle(String title) async {
    final db = await database;
    final result = await db.query(
      'songs',
      where: 'LOWER(title) LIKE ?',
      whereArgs: ['%${title.toLowerCase()}%'],
    );
    return result.map((json) => Song.fromMap(json)).toList();
  }

  /// The user's own songs that match [search], best first.
  Future<List<Song>> searchSongs(TitleSearch search) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT * FROM songs WHERE ${search.where.sql} '
      'ORDER BY ${search.rank.sql}, title ASC',
      [...search.where.args, ...search.rank.args],
    );
    return rows.map(Song.fromMap).toList();
  }

  // ==================== SONG LIST OPERATIONS ====================

  Future<SongList> createSongList(SongList songList) async {
    final db = await database;
    final id = await db.insert('song_lists', songList.toMap());
    return SongList(id: id, name: songList.name, createdAt: songList.createdAt);
  }

  Future<List<SongList>> readAllSongLists() async {
    final db = await database;
    const orderBy = 'createdAt ASC';
    final result = await db.query('song_lists', orderBy: orderBy);
    return result.map((json) => SongList.fromMap(json)).toList();
  }

  Future<int> updateSongList(SongList songList) async {
    final db = await database;
    return db.update(
      'song_lists',
      songList.toMap(),
      where: 'id = ?',
      whereArgs: [songList.id],
    );
  }

  Future<int> deleteSongList(int id) async {
    final db = await database;
    return await db.delete('song_lists', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== LIST-SONG OPERATIONS ====================

  Future<bool> addSongToList(int listId, int songId) async {
    final db = await database;

    // Prevent duplicate song in the same list
    final existing = await db.query(
      'list_songs',
      where: 'listId = ? AND songId = ?',
      whereArgs: [listId, songId],
    );
    if (existing.isNotEmpty) return false;

    // Get the max order for this list
    final result = await db.rawQuery(
      'SELECT MAX(`order`) as maxOrder FROM list_songs WHERE listId = ?',
      [listId],
    );

    final maxOrder = result.first['maxOrder'] as int? ?? -1;

    await db.insert('list_songs', {
      'listId': listId,
      'songId': songId,
      'order': maxOrder + 1,
    });
    return true;
  }

  Future<void> removeSongFromList(int listId, int songId) async {
    final db = await database;
    await db.delete(
      'list_songs',
      where: 'listId = ? AND songId = ?',
      whereArgs: [listId, songId],
    );
  }

  Future<List<Song>> getSongsInList(int listId) async {
    final db = await database;
    final result = await db.rawQuery(
      '''
      SELECT songs.* FROM songs
      INNER JOIN list_songs ON songs.id = list_songs.songId
      WHERE list_songs.listId = ?
      ORDER BY list_songs.`order` ASC
    ''',
      [listId],
    );

    return result.map((json) => Song.fromMap(json)).toList();
  }

  /// Songs per list id. Joins `songs` because deleting a song leaves its
  /// `list_songs` rows behind.
  Future<Map<int, int>> getSongCountsByList() async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT list_songs.listId, COUNT(*) AS cnt FROM list_songs
      INNER JOIN songs ON songs.id = list_songs.songId
      GROUP BY list_songs.listId
    ''');
    return {for (final r in result) r['listId'] as int: r['cnt'] as int};
  }

  Future<bool> isSongInList(int listId, int songId) async {
    final db = await database;
    final result = await db.query(
      'list_songs',
      where: 'listId = ? AND songId = ?',
      whereArgs: [listId, songId],
    );
    return result.isNotEmpty;
  }

  /// Returns the set of list IDs that already contain [songId], in a single
  /// query — use this instead of calling [isSongInList] once per list.
  Future<Set<int>> getListIdsContainingSong(int songId) async {
    final db = await database;
    final result = await db.query(
      'list_songs',
      columns: ['listId'],
      where: 'songId = ?',
      whereArgs: [songId],
    );
    return result.map((r) => r['listId'] as int).toSet();
  }

  Future<void> _createBibleHistoryTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bible_verse_history (
        id        INTEGER PRIMARY KEY AUTOINCREMENT,
        bookEnglish TEXT NOT NULL,
        bookTamil   TEXT NOT NULL,
        chapter     INTEGER NOT NULL,
        verseNumber INTEGER NOT NULL,
        timestamp   TEXT NOT NULL
      )
    ''');
  }

  Future<void> _ensureBibleHistorySchema(Database db) async {
    if (!await _tableExists(db, 'bible_verse_history')) {
      await _createBibleHistoryTable(db);
      return;
    }

    if (!await _hasColumn(db, 'bible_verse_history', 'verseText')) {
      return;
    }

    await db.transaction((txn) async {
      await txn.execute('''
        CREATE TABLE bible_verse_history_new (
          id          INTEGER PRIMARY KEY AUTOINCREMENT,
          bookEnglish TEXT NOT NULL,
          bookTamil   TEXT NOT NULL,
          chapter     INTEGER NOT NULL,
          verseNumber INTEGER NOT NULL,
          timestamp   TEXT NOT NULL
        )
      ''');

      await txn.execute('''
        INSERT INTO bible_verse_history_new (
          id,
          bookEnglish,
          bookTamil,
          chapter,
          verseNumber,
          timestamp
        )
        SELECT
          id,
          bookEnglish,
          bookTamil,
          chapter,
          verseNumber,
          timestamp
        FROM bible_verse_history
      ''');

      await txn.execute('DROP TABLE bible_verse_history');
      await txn.execute(
        'ALTER TABLE bible_verse_history_new RENAME TO bible_verse_history',
      );
    });
  }

  Future<bool> _tableExists(Database db, String tableName) async {
    final result = await db.query(
      'sqlite_master',
      columns: ['name'],
      where: 'type = ? AND name = ?',
      whereArgs: ['table', tableName],
      limit: 1,
    );
    return result.isNotEmpty;
  }

  Future<bool> _hasColumn(
    Database db,
    String tableName,
    String columnName,
  ) async {
    final result = await db.rawQuery('PRAGMA table_info($tableName)');
    return result.any((column) => column['name'] == columnName);
  }

  // ==================== SONG HISTORY ====================

  /// When each song was last opened: `songId` for the user's own songs,
  /// `remoteId` for synced ones.
  Future<void> _createSongHistoryTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS song_history (
        songId    INTEGER UNIQUE,
        remoteId  TEXT UNIQUE,
        timestamp TEXT NOT NULL
      )
    ''');
  }

  Future<void> insertSongHistory({int? songId, String? remoteId}) async {
    final db = await database;
    await db.insert('song_history', {
      'songId': songId,
      'remoteId': remoteId,
      'timestamp': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// The last [limit] songs opened, most recent first. Leaves out those deleted
  /// since.
  Future<List<({String timestamp, String title, Song? song, String? remoteId})>>
  getRecentSongs(int limit) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT songs.*, song_history.timestamp, song_history.remoteId,
             sync_song_detail.title AS syncedTitle
      FROM song_history
      LEFT JOIN songs ON songs.id = song_history.songId
      LEFT JOIN sync_song_detail
        ON sync_song_detail.remote_id = song_history.remoteId
      WHERE songs.id IS NOT NULL OR sync_song_detail.remote_id IS NOT NULL
      ORDER BY song_history.timestamp DESC
      LIMIT ?
      ''',
      [limit],
    );
    return [
      for (final row in rows)
        (
          timestamp: row['timestamp'] as String,
          title: (row['title'] ?? row['syncedTitle']) as String,
          song: row['id'] == null ? null : Song.fromMap(row),
          remoteId: row['remoteId'] as String?,
        ),
    ];
  }

  // ==================== BIBLE HISTORY ====================

  Future<void> insertBibleHistory({
    required String bookEnglish,
    required String bookTamil,
    required int chapter,
    required int verseNumber,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    // The same verse again on the same day only moves its time.
    final last = await db.query(
      'bible_verse_history',
      orderBy: 'id DESC',
      limit: 1,
    );
    if (last.isNotEmpty &&
        last.first['bookEnglish'] == bookEnglish &&
        last.first['chapter'] == chapter &&
        last.first['verseNumber'] == verseNumber &&
        (last.first['timestamp'] as String).startsWith(now.substring(0, 10))) {
      await db.update(
        'bible_verse_history',
        {'timestamp': now},
        where: 'id = ?',
        whereArgs: [last.first['id']],
      );
      return;
    }
    await db.insert('bible_verse_history', {
      'bookEnglish': bookEnglish,
      'bookTamil': bookTamil,
      'chapter': chapter,
      'verseNumber': verseNumber,
      'timestamp': now,
    });
  }

  /// Returns all history rows ordered most-recent first.
  Future<List<Map<String, dynamic>>> getBibleHistory() async {
    final db = await database;
    return db.query('bible_verse_history', orderBy: 'id DESC');
  }

  /// The last [limit] different verses, most recent first.
  Future<List<Map<String, dynamic>>> getRecentBibleVerses(int limit) async {
    final db = await database;
    return db.query(
      'bible_verse_history',
      columns: [
        'bookEnglish',
        'bookTamil',
        'chapter',
        'verseNumber',
        'MAX(timestamp) AS timestamp',
      ],
      groupBy: 'bookEnglish, chapter, verseNumber',
      orderBy: 'MAX(id) DESC',
      limit: limit,
    );
  }

  Future<void> clearBibleHistory() async {
    final db = await database;
    await db.delete('bible_verse_history');
  }

  Future<void> close() async {
    final db = await database;
    db.close();
  }

  // ==================== SYNC META ====================

  /// Returns the timestamp of the last sync run that saved songs — including
  /// cancelled or partially-failed runs — or null if nothing has ever synced.
  Future<DateTime?> getLastSyncedAt() async {
    final db = await database;
    final result = await db.query(
      'sync_meta',
      where: 'key = ?',
      whereArgs: ['last_synced_at'],
    );
    if (result.isEmpty) return null;
    return DateTime.tryParse(result.first['value'] as String);
  }

  /// Persists the last-synced timestamp.
  Future<void> saveLastSyncedAt(DateTime dt) async {
    final db = await database;
    await db.insert('sync_meta', {
      'key': 'last_synced_at',
      'value': dt.toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Reads an arbitrary integer value from [sync_meta]. Returns null when the
  /// key is absent or unparseable.
  Future<int?> getSyncMetaInt(String key) async {
    final db = await database;
    final result = await db.query(
      'sync_meta',
      where: 'key = ?',
      whereArgs: [key],
    );
    if (result.isEmpty) return null;
    return int.tryParse(result.first['value'] as String);
  }

  /// Persists an integer value into [sync_meta].
  Future<void> saveSyncMetaInt(String key, int value) async {
    final db = await database;
    await db.insert('sync_meta', {
      'key': key,
      'value': value.toString(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ==================== SYNC SONG INDEX ====================

  /// Number of songs listed in the local master index.
  Future<int> getSongIndexCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM sync_song_index',
    );
    return (result.first['cnt'] as int?) ?? 0;
  }

  /// Number of indexed songs that have no full detail row yet — i.e. what is
  /// still missing locally. Resolved entirely in SQL so it stays accurate
  /// without a network call.
  Future<int> getMissingSongCount() async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT COUNT(*) AS cnt FROM sync_song_index i
      WHERE NOT EXISTS (
        SELECT 1 FROM sync_song_detail d WHERE d.remote_id = i.remote_id
      )
    ''');
    return (result.first['cnt'] as int?) ?? 0;
  }

  /// Returns the set of remote IDs stored in the local song index table.
  Future<Set<String>> getAllLocalSongIndexIds() async {
    final db = await database;
    final result = await db.query('sync_song_index', columns: ['remote_id']);
    return result.map((r) => r['remote_id'] as String).toSet();
  }

  /// Upserts a batch of song index records (insert or replace).
  ///
  /// Wrapped in a transaction — the index is several thousand rows and an
  /// untransacted batch commits per-row, blocking long enough to drop frames.
  Future<void> upsertSongIndexBatch(List<SyncSongIndex> records) async {
    if (records.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final r in records) {
        batch.insert(
          'sync_song_index',
          r.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  // ==================== SYNC SONG DETAIL ====================

  /// Returns the set of remote IDs that already have full detail stored locally.
  Future<Set<String>> getLocalSongDetailIds() async {
    final db = await database;
    final result = await db.query('sync_song_detail', columns: ['remote_id']);
    return result.map((r) => r['remote_id'] as String).toSet();
  }

  /// Returns the count of fully-synced song detail records.
  Future<int> getSyncedSongCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM sync_song_detail',
    );
    return (result.first['cnt'] as int?) ?? 0;
  }

  /// Returns the subset of [remoteIds] that are NOT yet in the local detail table.
  ///
  /// Resolves the difference in SQL, chunked to stay under SQLite's 999
  /// bound-variable limit, instead of pulling every local id into a Dart Set.
  Future<List<String>> getMissingSongIds(List<String> remoteIds) async {
    if (remoteIds.isEmpty) return const [];
    final db = await database;
    const chunkSize = 900;
    final missing = <String>[];

    for (var start = 0; start < remoteIds.length; start += chunkSize) {
      final end = (start + chunkSize).clamp(0, remoteIds.length);
      final chunk = remoteIds.sublist(start, end);
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await db.rawQuery(
        'SELECT remote_id FROM sync_song_detail '
        'WHERE remote_id IN ($placeholders)',
        chunk,
      );
      final present = rows.map((r) => r['remote_id'] as String).toSet();
      missing.addAll(chunk.where((id) => !present.contains(id)));
    }
    return missing;
  }

  /// Upserts a batch of song detail records (insert or replace).
  Future<void> upsertSongDetailBatch(List<SyncSongDetail> records) async {
    if (records.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final r in records) {
        batch.insert(
          'sync_song_detail',
          r.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Returns only remote_id + title for songs starting with [letter].
  /// Much lighter than loading full lyrics — use this for list views.
  /// An empty [letter] is every song.
  Future<List<({String remoteId, String title})>>
  getSyncedSongTitlesByFirstLetter(String letter) async {
    final db = await database;
    final rows = await db.query(
      'sync_song_detail',
      columns: ['remote_id', 'title'],
      where: 'title LIKE ?',
      whereArgs: ['$letter%'],
      orderBy: 'title ASC',
    );
    return rows.map(_songTitle).toList();
  }

  /// Fetches a single full song detail record by its remote ID.
  /// Returns null if the song is not yet synced.
  Future<SyncSongDetail?> getSyncedSongDetailById(String remoteId) async {
    final db = await database;
    final rows = await db.query(
      'sync_song_detail',
      where: 'remote_id = ?',
      whereArgs: [remoteId],
    );
    if (rows.isEmpty) return null;
    return SyncSongDetail.fromMap(rows.first);
  }

  /// Synced songs that match [search], best first, and after them those that
  /// have it in their lyrics. Reads no lyrics into memory, so it can run as the
  /// user types.
  ///
  /// With a [letter], only titles that start with it, and no lyrics. At most
  /// [limit] songs, or all of them if it is null.
  Future<List<({String remoteId, String title})>> searchSyncedSongTitles(
    TitleSearch search, {
    String letter = '',
    int? limit,
  }) async {
    final db = await database;
    final inLyrics = letter.isEmpty ? search.inLyrics : null;
    final rows = await db.rawQuery(
      '''
      SELECT remote_id, title FROM sync_song_detail
      WHERE title LIKE ?
            AND (${search.where.sql} OR ${inLyrics?.sql ?? '0'})
      ORDER BY ${search.rank.sql}, title ASC
      LIMIT ${limit ?? -1}
      ''',
      [
        '$letter%',
        ...search.where.args,
        ...?inLyrics?.args,
        ...search.rank.args,
      ],
    );
    return rows.map(_songTitle).toList();
  }

  static ({String remoteId, String title}) _songTitle(
    Map<String, Object?> row,
  ) => (remoteId: row['remote_id'] as String, title: row['title'] as String);

  /// Full-text search across title and lyrics in synced songs.
  Future<List<SyncSongDetail>> searchSyncedSongs(String query) async {
    final db = await database;
    final lower = query.toLowerCase();
    final result = await db.query(
      'sync_song_detail',
      where: 'LOWER(title) LIKE ? OR LOWER(lyrics) LIKE ?',
      whereArgs: ['%$lower%', '%$lower%'],
      orderBy: 'title ASC',
    );
    return result.map(SyncSongDetail.fromMap).toList();
  }
}
