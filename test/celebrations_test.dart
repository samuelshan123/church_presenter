import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:church_presenter/models/background_preset.dart';
import 'package:church_presenter/models/bible_language.dart';
import 'package:church_presenter/models/celebration.dart';
import 'package:church_presenter/services/background_service.dart';
import 'package:church_presenter/services/bible_language_service.dart';
import 'package:church_presenter/services/celebration_service.dart';
import 'package:church_presenter/views/features/celebrations/utils/effect_system.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shelf/shelf.dart';

import 'support/fake_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeServer server;
  late BibleLanguageService languages;
  late CelebrationService service;
  late List<Map<String, dynamic>> sent;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = FakeServer();
    languages = BibleLanguageService();
    service = CelebrationService(
      serverService: server,
      languageService: languages,
    );
    sent = [];
    // Through JSON, because that is what a display gets.
    server.addPayloadListener(
      (payload) =>
          sent.add(jsonDecode(jsonEncode(payload)) as Map<String, dynamic>),
    );
  });

  CelebrationOccasion occasion(String id) =>
      service.occasions.firstWhere((occasion) => occasion.id == id);

  group('presets', () {
    test('have unique ids', () {
      final ids = [
        kPlainPreset,
        ...kScenePresets,
        ...kColourPresets,
      ].map((preset) => preset.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('every scene is served to displays', () async {
      for (final preset in kScenePresets) {
        final scene = preset.toPayload()['scene'];
        final response = await server.handler(
          Request('GET', Uri.parse('http://localhost/$scene')),
        );
        expect(response.statusCode, 200, reason: '$scene');
        expect(response.headers['content-type'], startsWith('image/svg+xml'));
      }
    });

    test('scenes are the only files served from that folder', () async {
      for (final path in ['scenes/none.svg', 'scenes/..%2Findex.html']) {
        final response = await server.handler(
          Request('GET', Uri.parse('http://localhost/$path')),
        );
        expect(response.statusCode, 404, reason: path);
      }
    });

    test('the display page needs nothing from the internet', () async {
      final page = await rootBundle.loadString(
        'assets/presenter/web/index.html',
      );
      final paths = [
        for (final match in RegExp(
          r'<script src="([^"]+)"|url\("([^"]+)"\)|@import (.+);',
        ).allMatches(page))
          match[1] ?? match[2] ?? match[3]!,
      ];
      expect(
        paths,
        unorderedEquals([
          'fonts/BalooThambi2.ttf',
          'textFit.js',
          'celebration.js',
        ]),
      );
      for (final path in paths) {
        final response = await server.handler(
          Request('GET', Uri.parse('http://localhost/$path')),
        );
        expect(response.statusCode, 200, reason: path);
        expect(
          await response.read().expand((bytes) => bytes).toList(),
          File('assets/presenter/web/$path').readAsBytesSync(),
          reason: path,
        );
      }
    });

    test('scenes work in displays that block outside links', () {
      for (final preset in kScenePresets) {
        final svg = File(preset.assetPath).readAsStringSync();
        expect(svg, contains('viewBox="0 0 1280 720"'), reason: preset.id);
        expect(svg, isNot(contains('href="http')), reason: preset.id);
      }
    });
  });

  group('saved colours', () {
    test('are found again by id, with text that reads on them', () {
      final dark = BackgroundPreset.custom(const Color(0xFF1E3A8A));
      final pale = BackgroundPreset.custom(const Color(0xFFFDE68A));
      expect(findBackgroundPreset(dark.id)?.toPayload(), dark.toPayload());
      expect(dark.toPayload()['css'], contains('#1e3a8a'));
      expect(dark.isLight, isFalse);
      expect(pale.isLight, isTrue);
      expect(findBackgroundPreset('custom-nonsense'), isNull);
    });

    test('are kept once each, newest first, and survive a restart', () async {
      final backgrounds = server.backgroundService;
      await backgrounds.addCustomPreset(const Color(0xFF111111));
      await backgrounds.addCustomPreset(const Color(0xFF222222));
      final first = await backgrounds.addCustomPreset(const Color(0xFF111111));
      await backgrounds.setPreset(first);

      final reopened = BackgroundService();
      await pumpEventQueue();
      expect(reopened.customPresets.map((preset) => preset.label), [
        '#111111',
        '#222222',
      ]);
      expect(reopened.preset?.id, first.id);

      await reopened.removeCustomPreset(first);
      expect(reopened.customPresets, hasLength(1));
      expect(reopened.preset?.id, first.id, reason: 'still on screen');
    });
  });

  group('slides', () {
    test('every occasion has a background and words in both languages', () {
      for (final occasion in service.occasions) {
        expect(
          findBackgroundPreset(occasion.slide.backgroundId),
          isNotNull,
          reason: occasion.id,
        );
        for (final language in BibleLanguage.values) {
          expect(
            occasion.slide.texts,
            contains(language),
            reason: '${occasion.id} ${language.name}',
          );
        }
      }
    });

    test('survive being saved', () {
      final slide = occasion('birthday').slide.copyWith(
        backgroundId: 'ocean',
        photo: () => 'photo.jpg',
        photoShape: PhotoShape.rounded,
        textColor: () => const Color(0xFFFACC15),
        effect: SlideEffect.balloons,
        amount: 80,
        entrance: TextEntrance.rise,
        texts: {
          BibleLanguage.english: const SlideText(name: 'Anna'),
          BibleLanguage.tamil: const SlideText(name: 'அன்னா'),
        },
      );
      final restored = CelebrationSlide.fromJson(
        jsonDecode(jsonEncode(slide.toJson())) as Map<String, dynamic>,
        occasion('blank').slide,
      );
      expect(restored.toJson(), slide.toJson());
    });

    test('from another app version fall back to the original', () {
      final original = occasion('christmas').slide;
      final restored = CelebrationSlide.fromJson({
        'backgroundId': 'removed',
        'effect': 'lasers',
      }, original);
      expect(restored.toJson(), original.toJson());
    });

    test('new year is the coming one until June', () {
      expect(upcomingNewYear(DateTime(2026, 12, 26)), 2027);
      expect(upcomingNewYear(DateTime(2027, 1, 1)), 2027);
    });
  });

  group('saved slides', () {
    late Directory documents;

    setUp(() {
      documents = Directory.systemTemp.createTempSync('celebrations_test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => documents.path,
          );
    });
    tearDown(() => documents.deleteSync(recursive: true));

    test('are copies: later edits to the occasion leave them alone', () async {
      final birthday = occasion('birthday');
      service.updateText(birthday, const SlideText(name: 'Anna'));
      service.saveAs(birthday, 'Anna');
      service.updateText(birthday, const SlideText(name: 'John'));

      final anna = service.savedSlides.single;
      await service.present(anna);
      expect(sent.last['metadata']['name'], 'Anna');
      expect(service.isOnScreen(anna), isTrue);
      expect(service.isOnScreen(birthday), isFalse);

      await service.present(birthday);
      expect(sent.last['metadata']['name'], 'John');
    });

    test('take over from the occasion that is on screen', () async {
      final birthday = occasion('birthday');
      await service.present(birthday);
      final copy = service.saveAs(birthday, 'Anna');
      expect(service.isOnScreen(copy), isTrue);
      expect(service.hasUnsentChanges(copy), isFalse);
      expect(service.isOnScreen(birthday), isFalse);
    });

    test('keep the words they were saved with', () async {
      await languages.setLanguage(BibleLanguage.english);
      service.saveAs(occasion('christmas'), 'Carol night');
      await languages.setLanguage(BibleLanguage.tamil);
      await service.present(service.savedSlides.single);
      expect(sent.last['metadata']['heading'], 'Merry Christmas');
    });

    test('survive a restart with their pictures', () async {
      final birthday = occasion('birthday');
      final picked = File('${documents.path}/picked.png')
        ..writeAsBytesSync([1]);
      await service.setImage(birthday, picked, asBackground: false);
      service.saveAs(birthday, 'Anna');
      service.saveAs(birthday, 'John');
      service.rename(service.savedSlides.last, 'Anna B');
      // The copies still need the picture the occasion no longer uses.
      await service.reset(birthday);
      await pumpEventQueue();

      final reopened = CelebrationService(
        serverService: server,
        languageService: languages,
      );
      await pumpEventQueue(times: 100);
      expect(reopened.savedSlides.map((slide) => slide.label), [
        'John',
        'Anna B',
      ]);
      final photo = reopened.slideFor(reopened.savedSlides.last).photo;
      expect(File(photo!).existsSync(), isTrue);

      await reopened.delete(reopened.savedSlides.first);
      expect(reopened.savedSlides.single.label, 'Anna B');
      expect(File(photo).existsSync(), isTrue);
      await reopened.delete(reopened.savedSlides.single);
      expect(File(photo).existsSync(), isFalse);
    });
  });

  group('presenting', () {
    test('starts the presenter and sends the slide', () async {
      expect(await service.present(occasion('christmas')), isTrue);
      expect(sent.single['type'], 'celebration');
      final metadata = sent.single['metadata'] as Map<String, dynamic>;
      expect(metadata['effect'], 'snow');
      expect(metadata['background']['preset']['scene'], 'scenes/bethlehem.svg');
      expect(service.isOnScreen(occasion('christmas')), isTrue);
      expect(service.isOnScreen(occasion('birthday')), isFalse);
    });

    test('reports a presenter that cannot start', () async {
      server.canStart = false;
      expect(await service.present(occasion('christmas')), isFalse);
      expect(sent, isEmpty);
      expect(service.isLive, isFalse);
    });

    test('edits reach displays only when presented again', () async {
      final birthday = occasion('birthday');
      await service.present(birthday);
      expect(service.hasUnsentChanges(birthday), isFalse);

      service.updateText(birthday, const SlideText(heading: 'Hello'));
      expect(sent, hasLength(1));
      expect(service.hasUnsentChanges(birthday), isTrue);

      await service.present(birthday);
      expect(sent.last['metadata']['heading'], 'Hello');
      expect(service.hasUnsentChanges(birthday), isFalse);
    });

    test('typed words stay when the Bible language changes', () async {
      final [birthday, christmas] = [
        occasion('birthday'),
        occasion('christmas'),
      ];
      service.updateText(birthday, const SlideText(heading: 'Hello'));
      await languages.setLanguage(BibleLanguage.english);
      await service.present(birthday);
      expect(sent.last['metadata']['heading'], 'Hello');
      await service.present(christmas);
      expect(sent.last['metadata']['heading'], 'Merry Christmas');
    });

    test('stopping brings back what was on screen before', () async {
      server.running = true;
      server.sendMessage('A verse', 'bible', {'book': 'John 3:16'});
      await service.present(occasion('birthday'));
      await service.present(occasion('christmas'));

      service.stop();
      expect(sent.last['type'], 'bible');
      expect(sent.last['content'], 'A verse');
      expect(sent.last['metadata'], {'book': 'John 3:16'});
      expect(service.isLive, isFalse);
    });

    test('stopping leaves a verse presented since then alone', () async {
      await service.present(occasion('birthday'));
      server.sendMessage('A verse', 'bible', null);
      final count = sent.length;
      service.stop();
      expect(sent, hasLength(count));
    });

    test('an effect is sent once and never replayed', () async {
      server.running = true;
      server.sendMessage('A verse', 'bible', null);
      service.fire(SlideEffect.confetti);
      expect(sent.last['burst']['kind'], 'confetti');
      expect(sent.last['content'], 'A verse');
      expect(server.currentPayload['burst'], isNull);
    });
  });

  group('tapping an effect over and over', () {
    // Three bursts' worth. One rocket becomes 46 sparks.
    for (final (effect, most) in [
      (SlideEffect.confetti, 600),
      (SlideEffect.balloons, 60),
      (SlideEffect.fireworks, 21 * 46),
      (SlideEffect.sparkles, 180),
    ]) {
      test('does not pile up ${effect.name}', () {
        final effects = EffectSystem(seed: 1);
        var peak = 0;
        for (var tap = 0; tap < 50; tap++) {
          effects.fire(effect);
          for (var frame = 0; frame < 6; frame++) {
            peak = math.max(peak, effects.burstPieceCount);
            effects.step(1 / 60);
          }
        }
        expect(peak, inInclusiveRange(1, most));

        // They all leave, and then there is room for a whole burst again.
        for (var frame = 0; frame < 60 * 20; frame++) {
          effects.step(1 / 60);
        }
        expect(effects.burstPieceCount, 0);
        effects.fire(effect);
        final usual = effect == SlideEffect.fireworks ? 7 : most ~/ 3;
        expect(effects.burstPieceCount, usual);
      });
    }

    test('leaves room for another effect', () {
      final effects = EffectSystem(seed: 1);
      for (var tap = 0; tap < 10; tap++) {
        effects.fire(SlideEffect.confetti);
      }
      effects.fire(SlideEffect.balloons);
      expect(effects.burstPieceCount, 620);
    });
  });
}
