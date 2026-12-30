import 'dart:typed_data';

import 'package:church_presenter/services/cast_service.dart';
import 'package:church_presenter/services/external_display_service.dart';
import 'package:church_presenter/services/local_name_publisher.dart';
import 'package:church_presenter/services/local_name_service.dart';
import 'package:church_presenter/services/server_service.dart';
import 'package:church_presenter/utils/mdns_message.dart';
import 'package:church_presenter/services/theme_service.dart';
import 'package:church_presenter/views/features/presenter/screens/presenter_screen.dart';
import 'package:church_presenter/views/features/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_publisher.dart';
import 'support/fake_server.dart';

/// A presenter on a hotspot that also has mobile data.
class _HotspotServer extends FakeServer {
  @override
  List<({String label, String url, bool isRecommended})>
  get serverUrlsWithLabels => const [
    (label: 'ap0', url: 'http://192.168.43.7:8901', isRecommended: true),
    (label: 'rmnet0', url: 'http://10.31.4.9:8901', isRecommended: false),
  ];
}

void main() {
  const host = 'present.local';
  const address = [192, 168, 43, 7];

  group('messages', () {
    test('a question for the name is read back', () {
      final message = MdnsMessage.tryParse(mdnsQuery(host))!;
      expect(message.isResponse, isFalse);
      expect(message.questions.single.name, host);
      expect(message.questions.single.wantsUnicast, isFalse);
    });

    test('an answer has the address, whatever was asked', () {
      for (final type in [1, 28, 65, 255]) {
        final message = MdnsMessage.tryParse(
          mdnsAnswer(host, address, questionType: type),
        )!;
        expect(message.isResponse, isTrue);
        expect(message.questions, isEmpty);
        expect(message.addresses.single.name, host);
        expect(message.addresses.single.address, address);
        expect(message.addresses.single.ttl, kMdnsTtl);
      }
    });

    test('a plain client gets its question and id back', () {
      final message = MdnsMessage.tryParse(
        mdnsAnswer(
          host,
          address,
          questionType: 28,
          replyTo: (name: host, type: 28, wantsUnicast: false),
          id: 0xbeef,
        ),
      )!;
      expect(message.id, 0xbeef);
      expect(message.questions.single.type, 28);
      expect(message.addresses.single.ttl, 10);
    });

    test('a shortened name and capitals are understood', () {
      final message = MdnsMessage.tryParse(
        Uint8List.fromList([
          0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, //
          7, ...'Present'.codeUnits, 5, ...'LOCAL'.codeUnits, 0, 0, 1, 0x80, 1,
          2, ...'tv'.codeUnits, 0xc0, 20, 0, 28, 0, 1,
        ]),
      )!;
      expect(message.questions, [
        (name: host, type: 1, wantsUnicast: true),
        (name: 'tv.local', type: 28, wantsUnicast: false),
      ]);
    });

    test('broken messages are ignored', () {
      final whole = mdnsAnswer(host, address);
      for (var length = 0; length < whole.length; length++) {
        expect(MdnsMessage.tryParse(whole.sublist(0, length)), isNull);
      }
      // A name that points at itself.
      expect(
        MdnsMessage.tryParse(
          Uint8List.fromList([
            0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0xc0, 12, 0, 1, 0, 1, //
          ]),
        ),
        isNull,
      );
    });
  });

  test('the hotspot of this phone is where displays are', () {
    bool isHotspot(String name, String addr, {bool isAndroid = true}) =>
        ServerService.isOwnHotspot(name, addr, isAndroid: isAndroid);
    expect(isHotspot('ap0', '192.168.43.7'), isTrue);
    expect(isHotspot('swlan0', '10.118.6.201'), isTrue);
    expect(isHotspot('bridge100', '172.20.10.1', isAndroid: false), isTrue);
    expect(isHotspot('wlan0', '192.168.1.5'), isFalse);
    expect(isHotspot('rmnet_data0', '10.31.4.9'), isFalse);
    // Internal on Apple devices, and a virtual machine on a Mac.
    expect(isHotspot('ap1', '192.168.1.5', isAndroid: false), isFalse);
    expect(isHotspot('bridge100', '192.168.64.1', isAndroid: false), isFalse);
  });

  test('what is typed becomes a name that works', () {
    for (final (typed, name) in [
      ('church', 'church'),
      (' Grace Church ', 'grace-church'),
      ('gracechurch.local', 'gracechurch'),
      ('http://Grace.local:8901/', 'grace'),
      ("St. John's", 'st-johns'),
      ('church 2', 'church-2'),
      ('--hall--', 'hall'),
      ('சபை', ''),
      ('சபை grace', 'grace'),
      ('.local', ''),
      ('', ''),
      ('a' * 90, 'a' * 40),
      ('${'a' * 39} b', 'a' * 39),
    ]) {
      expect(LocalNameService.cleanName(typed), name, reason: typed);
    }
  });

  group('service', () {
    late FakeServer server;
    late FakePublisher publisher;
    late List<LanAddress> addresses;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      server = _HotspotServer();
      publisher = FakePublisher();
      addresses = const [(interface: 3, address: '192.168.43.7')];
    });

    LocalNameService create() => LocalNameService(
      serverService: server,
      publisher: publisher,
      findAddresses: () async => addresses,
    );

    /// Runs [body] in test time, and lets go of the service's timer after it.
    void testService(
      String name,
      Future<void> Function(WidgetTester tester, LocalNameService service) body,
    ) => testWidgets(name, (tester) async {
      final service = create();
      await body(tester, service);
      service.dispose();
      await tester.pump(const Duration(seconds: 1));
      expect(publisher.host, isNull);
    });

    testService('there is a name only while presenting', (t, service) async {
      await t.pump(const Duration(seconds: 1));
      expect(service.url, isNull);
      await server.startServer();
      await t.pump(const Duration(seconds: 1));
      expect(service.url, 'http://present.local:8901');
      await server.stopServer();
      await t.pump(const Duration(seconds: 1));
      expect(service.url, isNull);
      expect(publisher.host, isNull);
    });

    testService('slides do not publish it again', (t, service) async {
      await server.startServer();
      await t.pump(const Duration(seconds: 1));
      server.sendMessage('Verse', 'text', null);
      await t.pump(const Duration(seconds: 25));
      expect(publisher.publishCount, 1);
    });

    testService('a second presenter gets its own name', (t, service) async {
      publisher.taken.addAll(['present.local', 'present-2.local']);
      await server.startServer();
      await t.pump(const Duration(seconds: 1));
      expect(service.url, 'http://present-3.local:8901');
    });

    testService('nothing stays published if every name is taken', (
      t,
      service,
    ) async {
      publisher.taken.addAll([
        'present.local',
        for (var i = 2; i < 10; i++) 'present-$i.local',
      ]);
      await server.startServer();
      await t.pump(const Duration(seconds: 2));
      expect(service.url, isNull);
      expect(publisher.host, isNull);
    });

    testService('a new IP keeps the name', (t, service) async {
      await server.startServer();
      await t.pump(const Duration(seconds: 1));
      addresses = const [(interface: 3, address: '10.118.6.201')];
      await t.pump(const Duration(seconds: 11));
      expect(publisher.addresses, addresses);
      expect(service.url, 'http://present.local:8901');
    });

    testService('a hotspot switched on later gets the name', (
      t,
      service,
    ) async {
      final hotspot = addresses;
      addresses = const [];
      await server.startServer();
      await t.pump(const Duration(seconds: 1));
      expect(service.url, isNull);
      addresses = hotspot;
      await t.pump(const Duration(seconds: 11));
      expect(service.url, 'http://present.local:8901');
    });

    testService('it tries again after a failure', (t, service) async {
      publisher.isFailing = true;
      await server.startServer();
      await t.pump(const Duration(seconds: 1));
      expect(service.url, isNull);
      publisher.isFailing = false;
      await t.pump(const Duration(seconds: 11));
      expect(service.url, 'http://present.local:8901');
    });

    testService('it moves on when another device takes the name', (
      t,
      service,
    ) async {
      await server.startServer();
      await t.pump(const Duration(seconds: 1));
      publisher.lost!(isTaken: true);
      await t.pump(const Duration(seconds: 1));
      expect(service.url, 'http://present-2.local:8901');
      // Dropped by the system: the same name again.
      publisher.lost!(isTaken: false);
      await t.pump(const Duration(seconds: 1));
      expect(service.url, 'http://present-2.local:8901');
    });

    testService('stopping while it starts leaves nothing behind', (
      t,
      service,
    ) async {
      await server.startServer();
      await t.pump(const Duration(milliseconds: 20));
      await server.stopServer();
      await t.pump(const Duration(seconds: 1));
      expect(service.url, isNull);
      expect(publisher.host, isNull);
    });

    testService('another name works at once, also while presenting', (
      t,
      service,
    ) async {
      publisher.taken.add('present.local');
      await server.startServer();
      await t.pump(const Duration(seconds: 1));
      expect(service.url, 'http://present-2.local:8901');
      service.setName('Grace Church');
      await t.pump();
      expect(service.url, isNull); // The old one no longer works.
      await t.pump(const Duration(seconds: 1));
      expect(service.url, 'http://grace-church.local:8901');
      expect(publisher.host, 'grace-church.local');

      // Twice in a row, while the first is still on its way.
      service.setName('one');
      await t.pump(const Duration(milliseconds: 20));
      service.setName('two');
      await t.pump(const Duration(seconds: 1));
      expect(service.url, 'http://two.local:8901');
      expect(publisher.host, 'two.local');

      await service.setName('சபை');
      expect(service.name, 'two');
    });

    testService('the name is remembered', (t, service) async {
      await service.setName('grace');
      final next = create();
      await t.pump();
      expect(next.name, 'grace');
      next.dispose();
      expect(service.url, isNull); // Not presenting.
    });

    for (final size in const [Size(320, 568), Size(667, 375)]) {
      testWidgets('the name can be changed in Settings on $size', (
        tester,
      ) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MultiProvider(
            providers: [ChangeNotifierProvider(create: (_) => create())],
            child: MaterialApp(
              home: SettingsScreen(
                themeService: ThemeService(),
                presenterConfig: server.presenterConfig,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('http://present.local:8901'),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Display address'));
        await tester.pumpAndSettle();

        final box = find.byType(TextField).last;
        final save = find.widgetWithText(FilledButton, 'Save');
        await tester.enterText(box, 'சபை');
        await tester.pump();
        expect(find.text('Use English letters or numbers.'), findsOneWidget);
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(save, findsOneWidget);

        await tester.enterText(box, 'Grace Church');
        await tester.pump();
        expect(
          find.text('Displays will open http://grace-church.local:8901'),
          findsOneWidget,
        );
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(find.text('http://grace-church.local:8901'), findsOneWidget);
        expect(find.textContaining('Saved. Open'), findsOneWidget);
      });
    }

    for (final (name, size, scale) in [
      ('small phone', const Size(320, 568), 1.3),
      ('tablet', const Size(820, 1180), 1.0),
    ]) {
      testWidgets('Presenter shows the name and the IP on a $name', (
        tester,
      ) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider(create: (_) => create()),
              ChangeNotifierProvider(
                create: (_) => CastService(serverService: server),
              ),
              ChangeNotifierProvider(
                create: (_) => ExternalDisplayService(serverService: server),
              ),
            ],
            child: MaterialApp(home: PresenterScreen(serverService: server)),
          ),
        );
        await server.startServer();
        await tester.pump();
        // Until the name works, only the IP.
        expect(find.text('ap0 · Recommended'), findsOneWidget);
        expect(find.textContaining('present.local'), findsNothing);

        await tester.pump(const Duration(seconds: 1));
        expect(find.text('http://present.local:8901'), findsOneWidget);
        expect(find.text('http://192.168.43.7:8901'), findsOneWidget);
        expect(find.text('http://10.31.4.9:8901'), findsNothing);

        await tester.tap(find.byTooltip('Change the name'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'grace');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle(const Duration(milliseconds: 200));
        expect(find.text('http://grace.local:8901'), findsOneWidget);

        // A long name stays readable, whole and clear of the buttons.
        final long = 'http://${'long-name-' * 3}church.local:8901';
        tester
            .element(find.byType(PresenterScreen))
            .read<LocalNameService>()
            .setName(long);
        await tester.pump(const Duration(seconds: 1));
        final address = find.text(long);
        expect(
          find.ancestor(of: address, matching: find.byType(FittedBox)),
          findsNothing,
        );
        expect(
          tester.renderObject<RenderParagraph>(address).didExceedMaxLines,
          isFalse,
        );
        expect(
          tester.getTopLeft(address).dy,
          greaterThanOrEqualTo(
            tester.getBottomLeft(find.byTooltip('Copy URL').first).dy,
          ),
        );
      });
    }
  });
}
