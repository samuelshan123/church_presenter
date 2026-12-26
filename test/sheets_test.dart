import 'package:church_presenter/views/features/bible/widgets/grid_selector_sheet.dart';
import 'package:church_presenter/views/widgets/confirm_sheet.dart';
import 'package:church_presenter/views/widgets/name_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Any overflow fails a widget test, so opening a sheet checks that it fits.
void main() {
  const screens = {
    'small phone': Size(320, 568),
    'phone on its side': Size(667, 375),
    'desktop': Size(1280, 800),
  };

  Future<BuildContext> open(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    return tester.element(find.byType(Scaffold));
  }

  for (final MapEntry(key: name, value: size) in screens.entries) {
    testWidgets('confirming works on a $name', (tester) async {
      final context = await open(tester, size);
      Future<bool> ask() => confirmAction(
        context,
        title: 'Delete Song',
        message: 'Permanently delete "A song with quite a long title"?',
      );

      final yes = ask();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(await yes, isTrue);

      final no = ask();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await no, isFalse);

      final closed = ask();
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(await closed, isFalse);
    });

    testWidgets('naming works on a $name', (tester) async {
      final context = await open(tester, size);
      final name = showNameSheet(
        context,
        title: 'Rename slide',
        label: 'Name',
        confirmLabel: 'Rename',
        initialValue: 'Anna',
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'John');
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      expect(await name, 'John');
    });

    testWidgets('picking a verse works on a $name', (tester) async {
      final context = await open(tester, size);
      int? picked;
      showGridSelectorSheet(
        context,
        title: 'Select Verse',
        itemCount: 176, // Psalm 119, the longest chapter.
        isSelectedIndex: (index) => index == 0,
        onSelectedIndex: (index) => picked = index,
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('176'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('176'));
      await tester.pumpAndSettle();
      expect(picked, 175);
      expect(find.text('Select Verse'), findsNothing);
    });
  }
}
