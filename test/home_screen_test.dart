import 'package:church_presenter/services/background_service.dart';
import 'package:church_presenter/services/bible_language_service.dart';
import 'package:church_presenter/services/cast_service.dart';
import 'package:church_presenter/services/celebration_service.dart';
import 'package:church_presenter/services/external_display_service.dart';
import 'package:church_presenter/services/theme_service.dart';
import 'package:church_presenter/views/features/bible/screens/bible_view_book_screen.dart';
import 'package:church_presenter/views/features/celebrations/widgets/celebration_slide_view.dart';
import 'package:church_presenter/views/features/home/widgets/home_tools.dart';
import 'package:church_presenter/views/features/home/widgets/live_bar.dart';
import 'package:church_presenter/views/features/home/widgets/live_slide_view.dart';
import 'package:church_presenter/views/features/home_screen.dart';
import 'package:church_presenter/views/features/presenter/screens/presenter_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'support/fake_server.dart';

/// Any overflow fails a widget test, so opening the screen checks that it fits.
void main() {
  const screens = {
    'small phone': Size(320, 568),
    'phone': Size(390, 844),
    'phone on its side': Size(667, 375),
    'tablet': Size(820, 1180),
    'desktop': Size(1280, 800),
  };
  const song = 'ஏகமாய் துதித்திடுவோம்';

  late FakeServer server;
  late CelebrationService celebrations;

  /// Answers for the database, by the table each query reads.
  Object? answer(MethodCall call) {
    if (call.method == 'getDatabasesPath') return '/tmp';
    if (call.method == 'openDatabase') return {'id': 1};
    if (call.method == 'insert') return 1;
    if (call.method != 'query') return null;

    final arguments = call.arguments as Map;
    final sql = arguments['sql'] as String;
    Map<String, Object> rows(List<String> columns, List<List<Object>> rows) => {
      'columns': columns,
      'rows': rows,
    };
    if (sql.contains('user_version')) {
      return rows(
        ['user_version'],
        [
          [6],
        ],
      );
    }
    if (sql.contains('COUNT(*)')) {
      return rows(
        ['cnt'],
        [
          [5444],
        ],
      );
    }
    if (sql.contains('GROUP BY bookEnglish')) {
      return rows(
        ['bookEnglish', 'bookTamil', 'chapter', 'verseNumber'],
        [
          ['Psalms', 'சங்கீதம்', 118, 24],
          ['John', 'யோவான்', 3, 16],
        ],
      );
    }
    if (sql.contains('sync_song_detail')) {
      final wanted = (arguments['arguments'] as List).first as String;
      return rows(
        ['remote_id', 'title'],
        [
          if (song.contains(wanted.replaceAll('%', ''))) ['7', song],
        ],
      );
    }
    return rows([], []);
  }

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({'bible_language': 'english'});
    PackageInfo.setMockInitialValues(
      appName: 'Church Presenter',
      packageName: 'church_presenter',
      version: '0.1.2',
      buildNumber: '3',
      buildSignature: '',
    );
    databaseFactory = databaseFactorySqflitePlugin;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.tekartik.sqflite'),
          (call) async => answer(call),
        );
    server = FakeServer();
  });

  /// Files and the faked database answer in real time, not in test time.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final language = BibleLanguageService();
    celebrations = CelebrationService(
      serverService: server,
      languageService: language,
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<BackgroundService>.value(
            value: server.backgroundService,
          ),
          ChangeNotifierProvider.value(value: language),
          ChangeNotifierProvider.value(value: celebrations),
          ChangeNotifierProvider(
            create: (_) => CastService(serverService: server),
          ),
          ChangeNotifierProvider(
            create: (_) => ExternalDisplayService(serverService: server),
          ),
        ],
        child: MaterialApp(
          home: HomeScreen(
            themeService: ThemeService(),
            serverService: server,
            presenterConfig: server.presenterConfig,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  /// The bar's own words, not the ones in its small picture.
  Finder inBar(String text) => find.byElementPredicate((element) {
    final widget = element.widget;
    return widget is Text &&
        widget.data == text &&
        element.findAncestorWidgetOfExactType<LiveBar>() != null &&
        element.findAncestorWidgetOfExactType<LiveSlideView>() == null;
  });

  Finder inPreview(String text) => find.descendant(
    of: find.byType(LiveSlideView),
    matching: find.textContaining(text),
  );

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField), query);
    await tester.pump(const Duration(milliseconds: 250));
    await settle(tester);
  }

  for (final MapEntry(key: name, value: size) in screens.entries) {
    for (final textScale in [1.0, 1.3]) {
      testWidgets('fits a $name, text x$textScale', (tester) async {
        await open(tester, size: size, textScale: textScale);
        expect(find.text('Not presenting'), findsOneWidget);
        await tester.tap(find.text('Start'));
        await tester.pump();
        expect(find.text('No network found'), findsOneWidget);
        server.sendMessage('A long verse. ' * 60, 'bible', {
          'book': 'Esther 8:9',
        });
        await tester.pump();
        expect(inBar('Esther 8:9'), findsOneWidget);
        expect(inBar('No screens yet'), findsOneWidget);
        expect(inPreview('A long verse.'), findsOneWidget);

        await search(tester, 'john 3:16');
        expect(find.text('Show'), findsWidgets);
        await search(tester, 'nothing has this name');
        expect(find.textContaining('Nothing found'), findsOneWidget);
      });
    }
  }

  testWidgets('a recent verse goes on the displays and off again', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('5,444 songs'), findsOneWidget);

    // Nothing is running yet, so this also starts the presenter.
    final show = find.text('Show').first;
    await tester.ensureVisible(show);
    await tester.tap(show);
    await settle(tester);
    expect(server.isRunning, isTrue);
    expect(server.currentSlide.type, 'bible');
    expect(server.currentSlide.metadata, {'book': 'Psalms 118:24'});
    expect(find.text('Live'), findsOneWidget);

    expect(inBar('Psalms 118:24'), findsOneWidget);
    expect(inPreview('This is the day'), findsOneWidget);

    // The second tap of a double tap must not reach Stop.
    final button = tester.getCenter(find.text('Clear'));
    await tester.tapAt(button);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(button);
    await tester.pump();
    expect(server.currentSlide.content, '');
    expect(inPreview('This is the day'), findsNothing);
    expect(server.isRunning, isTrue);
    expect(find.byType(PresenterScreen), findsNothing);

    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(server.isRunning, isFalse);
    expect(find.text('The screens are off'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('the bar counts the screens', (tester) async {
    server.running = true;
    await open(tester);
    expect(inBar('No screens yet'), findsOneWidget);

    server.screens = 1;
    server.sendMessage('Grace', 'bible', {'book': 'John 1:16'});
    await tester.pump();
    expect(inBar('John 1:16'), findsOneWidget);
    expect(inBar('Live on 1 screen'), findsOneWidget);

    server.screens = 2;
    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(inBar('Nothing showing'), findsOneWidget);
    expect(inBar('Live on 2 screens'), findsOneWidget);
  });

  testWidgets('says so when the presenter cannot start', (tester) async {
    server.canStart = false;
    await open(tester);
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('Could not start the presenter.'), findsOneWidget);
    expect(find.text('Not presenting'), findsOneWidget);
  });

  testWidgets('searching finds verses, chapters and songs', (tester) async {
    await open(tester);

    await search(tester, 'John 3:16');
    expect(find.text('John 3:16'), findsWidgets);
    expect(find.text('1 John 3:16'), findsOneWidget);
    expect(find.byType(HomeTools), findsNothing);
    await tester.tap(find.text('Show').first);
    await settle(tester);
    expect(server.currentSlide.metadata, {'book': 'John 3:16'});
    expect(inBar('John 3:16'), findsOneWidget);

    // There is no verse 99, so the chapter is the closest thing to offer.
    await search(tester, 'psalm 23:99');
    expect(find.text('Psalms 23'), findsOneWidget);

    await search(tester, 'ஏகமாய்');
    expect(find.text(song), findsOneWidget);

    // Back closes the search and keeps the app open.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(HomeTools), findsOneWidget);
    expect(find.text('ஏகமாய்'), findsNothing);
  });

  testWidgets('a verse opens in the Bible, the address opens Presenter', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('Addresses and screens'));
    await settle(tester);
    expect(find.byType(PresenterScreen), findsOneWidget);
    await tester.pageBack();
    await settle(tester);

    await search(tester, 'John 3:16');
    await tester.tap(find.text('John 3:16').last);
    await settle(tester);
    final bible = tester.widget<BibleViewBookScreen>(
      find.byType(BibleViewBookScreen),
    );
    expect(bible.book.english, 'John');
    expect(bible.initialChapter, 3);
    expect(bible.initialVerseNumber, 16);
    expect(server.isRunning, isFalse, reason: 'opening is not presenting');
  });

  testWidgets('a celebration shows as it was presented', (tester) async {
    await open(tester);
    await celebrations.present(celebrations.occasions[1]);
    await tester.pump();
    final view = tester.widget<CelebrationSlideView>(
      find.byType(CelebrationSlideView),
    );
    expect(view.slide, celebrations.occasions[1].slide);
    expect(
      inBar(server.currentSlide.content.split('\n').first),
      findsOneWidget,
    );

    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(celebrations.isLive, isFalse);
    expect(find.byType(CelebrationSlideView), findsNothing);
  });
}
