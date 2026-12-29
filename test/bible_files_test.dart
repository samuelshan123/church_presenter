import 'dart:io';

import 'package:church_presenter/models/bible_language.dart';
import 'package:church_presenter/services/bible_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final language in ['ta', 'en']) {
    test('the app has every $language book, compressed', () async {
      final books = [
        for (final file in Directory('assets/bible/$language').listSync())
          if (file is File && file.path.endsWith('.json')) file,
      ];
      expect(books, hasLength(66));
      for (final book in books) {
        final inApp = Uint8List.sublistView(await rootBundle.load(book.path));
        final bytes = book.readAsBytesSync();
        expect(inApp.length, lessThan(bytes.length / 2), reason: book.path);
        expect(gzip.decode(inApp), bytes, reason: book.path);
      }
    });
  }

  test('reads every book in both languages', () async {
    final service = BibleService();
    final books = await service.loadBooks();
    expect(books, hasLength(66));
    for (final book in books) {
      final chapters = await service.getChapterCount(book.english);
      for (final language in BibleLanguage.values) {
        final verses = await service.getVerses(
          book.english,
          chapters,
          language: language,
        );
        expect(verses, isNotEmpty, reason: '${book.english} $language');
      }
    }
    final john = await service.getVerses(
      'John',
      3,
      language: BibleLanguage.english,
    );
    expect(john[15].verseText, startsWith('For God so loved the world'));
  });
}
