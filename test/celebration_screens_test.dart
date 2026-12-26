import 'package:church_presenter/services/background_service.dart';
import 'package:church_presenter/services/bible_language_service.dart';
import 'package:church_presenter/services/celebration_service.dart';
import 'package:church_presenter/views/features/backgrounds/screens/background_screen.dart';
import 'package:church_presenter/views/features/celebrations/screens/celebration_editor_screen.dart';
import 'package:church_presenter/views/features/celebrations/screens/celebrations_screen.dart';
import 'package:church_presenter/views/features/celebrations/widgets/celebration_slide_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';

/// Any overflow fails a widget test, so opening a screen checks that it fits.
void main() {
  const screens = {
    'small phone': Size(320, 568),
    'phone': Size(390, 844),
    'phone on its side': Size(667, 375),
    'desktop': Size(1280, 800),
  };

  late FakeServer server;
  late CelebrationService service;

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({
      'background_custom_presets': ['custom-1e3a8a', 'custom-fde68a'],
    });
    server = FakeServer();
  });

  Future<void> open(
    WidgetTester tester,
    Widget Function() screen, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final languageService = BibleLanguageService();
    service = CelebrationService(
      serverService: server,
      languageService: languageService,
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<BackgroundService>.value(
            value: server.backgroundService,
          ),
          ChangeNotifierProvider.value(value: languageService),
          ChangeNotifierProvider.value(value: service),
        ],
        child: MaterialApp(home: screen()),
      ),
    );
    // Not pumpAndSettle: the preview never stops moving.
    await tester.pump(const Duration(milliseconds: 500));
  }

  Widget editor() => CelebrationEditorScreen(
    serverService: server,
    occasion: service.occasions.first,
  );

  for (final MapEntry(key: name, value: size) in screens.entries) {
    for (final textScale in [1.0, 1.3]) {
      testWidgets('screens fit a $name, text x$textScale', (tester) async {
        server.running = true;

        await open(
          tester,
          () => CelebrationsScreen(serverService: server),
          size: size,
          textScale: textScale,
        );
        service.saveAs(service.occasions.first, 'A saved slide, long name');
        await service.present(service.savedSlides.first);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Stop'), findsOneWidget);

        await open(tester, editor, size: size, textScale: textScale);
        await service.present(service.occasions.first);
        final tabs = DefaultTabController.of(
          tester.element(find.byType(TabBar)),
        );
        for (final (i, tab) in [
          (1, 'Image'),
          (2, 'Background'),
          (3, 'Animation'),
          (0, 'Text'),
        ]) {
          // The button around the label takes the tap, not the label itself.
          await tester.tap(find.widgetWithText(Tab, tab), warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 500));
          expect(tabs.index, i);
        }

        await open(
          tester,
          () => BackgroundScreen(serverService: server),
          size: size,
          textScale: textScale,
        );
      });
    }
  }

  testWidgets('typing waits for Update before it reaches displays', (
    tester,
  ) async {
    await open(tester, editor);
    expect(find.text('Present a slide to use these effects'), findsOneWidget);

    await tester.tap(find.text('Present'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(server.currentSlide.type, 'celebration');
    expect(find.text('Play again'), findsOneWidget);
    expect(find.text('Tap to fire on the screen now'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), 'Anna');
    await tester.pump();
    expect(server.currentSlide.metadata?['name'], '');

    await tester.tap(find.text('Update screen'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(server.currentSlide.metadata?['name'], 'Anna');

    await tester.tap(find.text('Stop'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(server.currentSlide.type, 'text');
    expect(find.text('Present'), findsOneWidget);
  });

  testWidgets('a slide can be saved, played with one tap and deleted', (
    tester,
  ) async {
    await open(tester, () => CelebrationsScreen(serverService: server));
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    expect(find.text('My slides'), findsNothing);
    await tester.tap(find.text('Birthday'));
    await settle();
    await tester.enterText(find.byType(TextField).at(1), 'Anna');
    await tester.tap(find.text('Save'));
    await settle();
    expect(find.widgetWithText(TextField, 'Anna - Birthday'), findsOneWidget);
    await tester.tap(find.text('Save').last);
    await settle();

    // From here on it is the saved slide, which has no use for a Save button.
    expect(find.text('Save'), findsNothing);
    await tester.enterText(find.byType(TextField).at(1), 'Anna B');
    await settle();
    final birthday = service.occasions.first;
    expect(service.slideFor(birthday).textIn(service.language).name, 'Anna');
    Navigator.pop(tester.element(find.byType(CelebrationEditorScreen)));
    await settle();

    expect(find.text('My slides'), findsOneWidget);
    await tester.tap(find.byTooltip('Present Anna - Birthday'));
    await settle();
    expect(server.currentSlide.metadata?['name'], 'Anna B');

    await tester.tap(find.text('Anna - Birthday'));
    await settle();
    await tester.tap(find.byType(PopupMenuButton<VoidCallback>));
    await settle();
    await tester.tap(find.text('Delete'));
    await settle();
    await tester.tap(find.text('Delete'));
    await settle();
    expect(find.text('My slides'), findsNothing);
    expect(service.savedSlides, isEmpty);
  });

  testWidgets('a long Tamil word shrinks instead of breaking', (tester) async {
    await open(
      tester,
      () => CelebrationEditorScreen(
        serverService: server,
        occasion: service.occasions.firstWhere((o) => o.id == 'easter'),
      ),
    );
    final heading = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byType(CelebrationSlideView),
        matching: find.text('உயிர்த்தெழுந்தார்'),
      ),
    );
    final lineHeight = heading.text.style!.fontSize! * 1.1;
    expect(heading.size.height, lessThan(lineHeight * 1.5));
  });

  testWidgets('a colour can be added, used and removed', (tester) async {
    await open(tester, () => BackgroundScreen(serverService: server));
    Object? css() =>
        ((server.currentPayload['background'] as Map)['preset']
            as Map?)?['css'];

    await tester.ensureVisible(find.text('#FDE68A'));
    await tester.tap(find.text('#FDE68A'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(css(), contains('#fde68a'));

    await tester.tap(find.byTooltip('Remove #FDE68A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove #FDE68A'), findsNothing);

    // The picker starts from the colour in use, so Save alone brings it back.
    await tester.ensureVisible(find.text('Add colour'));
    await tester.tap(find.text('Add colour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove #FDE68A'), findsOneWidget);
    expect(css(), contains('#fde68a'));
  });

  testWidgets('a preset goes behind songs and verses, Clear removes it', (
    tester,
  ) async {
    await open(tester, () => BackgroundScreen(serverService: server));
    await tester.ensureVisible(find.text('Bethlehem'));
    await tester.tap(find.text('Bethlehem'));
    await tester.pump(const Duration(milliseconds: 500));

    Object? preset() => (server.currentPayload['background'] as Map)['preset'];
    expect((preset()! as Map)['scene'], 'scenes/bethlehem.svg');

    await tester.ensureVisible(find.text('Clear'));
    await tester.tap(find.text('Clear'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(preset(), isNull);
  });
}
