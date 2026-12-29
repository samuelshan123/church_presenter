import 'dart:convert';
import 'dart:io';

import 'package:church_presenter/db/models/bible_book.dart';
import 'package:church_presenter/utils/bible_reference.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final books = [
    for (final json
        in jsonDecode(File('assets/bible/Books.json').readAsStringSync())
            as List)
      BibleBook.fromJson(json as Map<String, dynamic>),
  ];
  List<String> find(String name) => [
    for (final book in matchBibleBooks(books, name)) book.english,
  ];

  test('reads references the way people type them', () {
    const cases = {
      'John 3:16': (book: 'John', chapter: 3, verse: 16),
      'john 3 16': (book: 'john', chapter: 3, verse: 16),
      'John 3.16': (book: 'John', chapter: 3, verse: 16),
      'John3:16': (book: 'John', chapter: 3, verse: 16),
      'John 3:16-18': (book: 'John', chapter: 3, verse: 16),
      'John 3:': (book: 'John', chapter: 3, verse: null),
      'Psalms 23': (book: 'Psalms', chapter: 23, verse: null),
      '1 cor. 13:4': (book: '1 cor', chapter: 13, verse: 4),
      '1john 4 8': (book: '1john', chapter: 4, verse: 8),
      'Song of Songs 2': (book: 'Song of Songs', chapter: 2, verse: null),
      'யோவான் 3:16': (book: 'யோவான்', chapter: 3, verse: 16),
      'psalms': (book: 'psalms', chapter: null, verse: null),
    };
    for (final MapEntry(key: text, value: reference) in cases.entries) {
      expect(parseBibleReference(text), reference, reason: text);
    }
    expect(parseBibleReference('316'), isNull);
    expect(parseBibleReference(''), isNull);
  });

  test('puts the closest book first', () {
    expect(find('john'), ['John', '1 John', '2 John', '3 John']);
    expect(find('1 john'), ['1 John']);
    expect(find('1cor'), ['1 Corinthians']);
    expect(find('யோவான்').first, 'John');
    expect(find('ps'), ['Psalms']);
    expect(find('amazing grace'), isEmpty);
    expect(find('ஆ'), isEmpty, reason: 'one letter is a song, not a book');
  });

  test('finds every book by both of its names', () {
    for (final book in books) {
      expect(find(book.english).first, book.english);
      expect(find(book.tamil).first, book.english);
    }
    expect(find('லூக்கா'), ['Luke'], reason: 'as it is normally spelt');
  });
}
