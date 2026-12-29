import 'package:church_presenter/db/models/bible_book.dart';
import 'package:church_presenter/db/models/song.dart';
import 'package:church_presenter/main.dart';
import 'package:church_presenter/services/bible_service.dart';
import 'package:church_presenter/views/features/bible/screens/bible_view_book_screen.dart';
import 'package:church_presenter/views/features/canvas/screens/canvas_screen.dart';
import 'package:church_presenter/views/features/songs/screens/view_song_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_database.dart';
import 'support/fake_server.dart';

void main() {
  late FakeServer server;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    fakeDatabase();
    server = FakeServer();
  });

  Future<void> open(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: globalPresenterConfig),
          ChangeNotifierProvider.value(value: globalBibleLanguage),
        ],
        child: MaterialApp(home: screen),
      ),
    );
    // The Bible is read from real files.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
  }

  Widget song() => ViewSongScreen(
    song: Song(title: 'Song', content: 'First verse\n\nSecond verse'),
    serverService: server,
  );

  Widget bible({int? verse}) => BibleViewBookScreen(
    book: BibleBook(english: 'John', tamil: 'யோவான்'),
    bibleService: BibleService(),
    serverService: server,
    initialChapter: 3,
    initialVerseNumber: verse,
  );

  Finder start() => find.widgetWithText(FilledButton, 'Start');

  for (final (name, size, textScale) in [
    ('small phone', const Size(320, 568), 1.3),
    ('phone on its side', const Size(667, 375), 1.0),
    ('tablet', const Size(820, 1180), 1.0),
  ]) {
    testWidgets('Start fits a song on a $name', (tester) async {
      await open(tester, song(), size: size, textScale: textScale);
      expect(find.text('Not presenting'), findsOneWidget);
      await tester.tap(start());
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.text('Clear'), findsOneWidget);
    });
  }

  testWidgets('Start in a song shows the verse that was picked', (
    tester,
  ) async {
    await open(tester, song());
    await tester.tap(find.text('Second verse'));
    await tester.pump();
    expect(server.currentSlide.content, '');

    // The second tap of a double tap lands on Clear.
    final button = tester.getCenter(start());
    await tester.tapAt(button);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Clear'), findsOneWidget);
    await tester.tapAt(button);
    await tester.pump(const Duration(seconds: 1));
    expect(server.isRunning, isTrue);
    expect(server.currentSlide.content, 'Second verse');
    expect(find.textContaining('Presenter started'), findsOneWidget);

    await tester.tap(find.text('Prev'));
    await tester.pump();
    expect(server.currentSlide.content, 'First verse');
    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(server.currentSlide.content, '');
  });

  testWidgets('Start in a song shows nothing if no verse was picked', (
    tester,
  ) async {
    await open(tester, song());
    await tester.tap(start());
    await tester.pump(const Duration(seconds: 1));
    expect(server.isRunning, isTrue);
    expect(server.currentSlide.content, '');
  });

  testWidgets('says so if the presenter can not start', (tester) async {
    server.canStart = false;
    await open(tester, song());
    await tester.tap(start());
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Could not start the presenter.'), findsOneWidget);
    expect(start(), findsOneWidget);
    server.canStart = true;
    await tester.tap(start());
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Clear'), findsOneWidget);
  });

  testWidgets('a song notices the presenter starting elsewhere', (
    tester,
  ) async {
    await open(tester, song());
    await server.startServer();
    await tester.pump();
    expect(start(), findsNothing);
    expect(find.text('Clear'), findsOneWidget);
  });

  testWidgets('Start in the Bible shows a verse that was asked for', (
    tester,
  ) async {
    await open(tester, bible(verse: 16));
    await tester.tap(start());
    await tester.pump(const Duration(seconds: 1));
    expect(server.currentSlide.type, 'bible');
    expect(server.currentSlide.metadata?['book'], endsWith(' 3:16'));
  });

  testWidgets('Start in the Bible does not show verse 1 by itself', (
    tester,
  ) async {
    await open(tester, bible());
    await tester.tap(start());
    await tester.pump(const Duration(seconds: 1));
    expect(server.isRunning, isTrue);
    expect(server.currentSlide.content, '');
  });

  testWidgets('Present on the canvas starts the presenter', (tester) async {
    await open(tester, CanvasScreen(serverService: server));
    await tester.tap(find.text('Present'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(server.isRunning, isTrue);
    expect(find.text('Live'), findsOneWidget);
  });
}
