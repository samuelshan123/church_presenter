import '../db/models/bible_book.dart';

/// A place in the Bible as the user typed it, before the book is looked up.
typedef BibleReference = ({String book, int? chapter, int? verse});

final RegExp _referencePattern = RegExp(
  r'^\s*([1-3]?[^\d:.,]+?)[\s.]*' // Book, which may start with a number.
  r'(?:(\d{1,3})(?:[\s:.,]+(\d{1,3}))?' // Chapter, then verse.
  r'[\s:.,]*(?:[-–]\s*\d*\s*)?)?$', // Half-typed, or the end of a range.
);

/// Reads "John 3:16", "யோவான் 3", "1 cor 13 4" or just "psalms". Null if
/// [text] can't be a reference.
BibleReference? parseBibleReference(String text) {
  final match = _referencePattern.firstMatch(text);
  if (match == null) return null;
  return (
    book: match[1]!.trim(),
    chapter: int.tryParse(match[2] ?? ''),
    verse: int.tryParse(match[3] ?? ''),
  );
}

/// The books whose Tamil or English name starts with [name], best match first.
/// "John" finds John and then 1, 2 and 3 John.
List<BibleBook> matchBibleBooks(List<BibleBook> books, String name) {
  final wanted = _normalise(name);
  // One letter is far more likely to be the start of a song.
  if (wanted.length < 2) return const [];

  final exact = <BibleBook>[];
  final starts = <BibleBook>[];
  final numbered = <BibleBook>[];
  for (final book in books) {
    final names = [_normalise(book.english), _normalise(book.tamil)];
    if (names.contains(wanted)) {
      exact.add(book);
    } else if (names.any((name) => name.startsWith(wanted))) {
      starts.add(book);
    } else if (names.any(
      (name) =>
          name.startsWith(RegExp('[1-3]')) &&
          name.substring(1).startsWith(wanted),
    )) {
      numbered.add(book);
    }
  }
  return [...exact, ...starts, ...numbered];
}

String _normalise(String name) => name
    .toLowerCase()
    .replaceAll(RegExp(r'[\s.]'), '')
    // Books.json spells Luke with both a short and a long "u" sign.
    .replaceAll('\u0BC1\u0BC2', '\u0BC2');
