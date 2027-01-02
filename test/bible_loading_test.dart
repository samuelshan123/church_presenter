import 'dart:async';

import 'package:church_presenter/db/models/bible_book.dart';
import 'package:church_presenter/db/models/bible_verse.dart';
import 'package:church_presenter/main.dart';
import 'package:church_presenter/models/bible_language.dart';
import 'package:church_presenter/services/bible_service.dart';
import 'package:church_presenter/views/features/bible/screens/bible_view_book_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_database.dart';
import 'support/fake_server.dart';

/// Two books that load only when the test says so: Micah, with 10 verses, and
/// Hosea, with 12.
class _SlowBible extends BibleService {
  final Map<String, Completer<void>> loads = {
    'Micah': Completer<void>(),
    'Hosea': Completer<void>(),
  };

  @override
  Future<List<BibleBook>> loadBooks() async => [
    BibleBook(english: 'Micah', tamil: 'மீகா'),
    BibleBook(english: 'Hosea', tamil: 'ஓசியா'),
  ];

  @override
  Future<int> getChapterCount(String bookName) async => 1;

  @override
  Future<List<BibleVerse>> getVerses(
    String bookName,
    int chapter, {
    BibleLanguage language = BibleLanguage.tamil,
  }) async {
    await loads[bookName]!.future;
    return [
      for (var number = 1; number <= (bookName == 'Micah' ? 10 : 12); number++)
        BibleVerse(
          bookName: bookName,
          chapter: chapter,
          verseNumber: number,
          verseText: '$bookName verse',
        ),
    ];
  }
}

void main() {
  late _SlowBible bible;
  late FakeServer server;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    fakeDatabase();
    server = FakeServer()..running = true;
  });

  /// A spinner never settles, so this only waits for sheets to open or close.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// Opens Micah and picks Hosea before Micah has loaded.
  Future<void> switchWhileLoading(WidgetTester tester) async {
    // Not in setUp(), where its loads would finish outside the test's clock.
    bible = _SlowBible();
    tester.view
      ..physicalSize =
          const Size(390, 2400) // Tall enough for every verse.
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: globalPresenterConfig),
          ChangeNotifierProvider.value(value: globalBibleLanguage),
        ],
        child: MaterialApp(
          home: BibleViewBookScreen(
            book: BibleBook(english: 'Micah', tamil: 'மீகா'),
            bibleService: bible,
            serverService: server,
          ),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('மீகா'));
    await settle(tester);
    await tester.tap(find.text('ஓசியா'));
    await settle(tester);
  }

  void expectHosea() {
    expect(find.text('ஓசியா'), findsOneWidget);
    expect(find.textContaining('Micah'), findsNothing);
    expect(find.textContaining('Hosea verse'), findsNWidgets(12));
  }

  testWidgets('never shows the verses of the book before', (tester) async {
    await switchWhileLoading(tester);

    bible.loads['Micah']!.complete();
    await settle(tester);
    expect(find.textContaining('Micah'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    bible.loads['Hosea']!.complete();
    await settle(tester);
    expectHosea();
  });

  testWidgets('keeps the right verses if the book before loads last', (
    tester,
  ) async {
    await switchWhileLoading(tester);
    bible.loads['Hosea']!.complete();
    await settle(tester);
    bible.loads['Micah']!.complete();
    await settle(tester);
    expectHosea();

    await tester.tap(find.text('12. Hosea verse'));
    await settle(tester);
    expect(server.currentSlide.content, 'Hosea verse');
    expect(server.currentSlide.metadata?['book'], 'ஓசியா 1:12');
  });

  testWidgets('ignores an error from the book before', (tester) async {
    await switchWhileLoading(tester);
    bible.loads['Hosea']!.complete();
    await settle(tester);
    bible.loads['Micah']!.completeError('broken');
    await settle(tester);
    expect(find.textContaining('Failed'), findsNothing);
    expectHosea();
  });

  testWidgets('can be closed while a book is loading', (tester) async {
    await switchWhileLoading(tester);
    await tester.pumpWidget(const SizedBox());
    bible.loads['Micah']!.complete();
    bible.loads['Hosea']!.complete();
    await settle(tester);
    expect(tester.takeException(), isNull);
  });
}
