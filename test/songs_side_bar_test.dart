import 'package:church_presenter/db/models/song_list.dart';
import 'package:church_presenter/views/features/songs/widgets/songs_side_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Any overflow fails a widget test, so showing the side bar checks that it fits.
void main() {
  const screens = {
    'small phone': Size(320, 568),
    'phone on its side': Size(667, 375),
    'desktop': Size(1280, 800),
  };
  final lists = [
    SongList(id: 1, name: SongList.defaultListName),
    SongList(id: 2, name: 'A list with a name far too long for the side bar'),
    SongList(id: 3, name: 'Sunday service'),
  ];

  for (final MapEntry(key: name, value: size) in screens.entries) {
    testWidgets('every row of the side bar works on a $name', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final taps = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Drawer(
              child: SongsSideBar(
                songCount: 5444,
                lists: lists,
                listCounts: const {1: 6, 3: 5},
                onAllSongs: () => taps.add('all'),
                onList: (list) => taps.add('list ${list.id}'),
                onNewList: () => taps.add('new'),
                onEditLists: () => taps.add('edit'),
                onWebSearch: () => taps.add('web'),
                onSync: () => taps.add('sync'),
              ),
            ),
          ),
        ),
      );
      expect(find.text('5,444 songs'), findsOneWidget);

      Future<void> tap(Finder finder) async {
        await tester.scrollUntilVisible(finder, 80);
        // It may still be half behind the edge.
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
      }

      await tap(find.text('All Songs'));
      await tap(find.byTooltip('Rename or delete lists'));
      for (final list in lists) {
        await tap(find.text(list.name));
      }
      await tap(find.text('New list'));
      await tap(find.text('Web Search (beta)'));
      await tap(find.text('Sync Songs'));
      expect(taps, [
        'all',
        'edit',
        'list 1',
        'list 2',
        'list 3',
        'new',
        'web',
        'sync',
      ]);
    });
  }

  testWidgets('a list without songs shows 0', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SongsSideBar(
            songCount: 1,
            lists: [lists.first],
            listCounts: const {},
            onAllSongs: () {},
            onList: (_) {},
            onNewList: () {},
            onEditLists: () {},
            onWebSearch: () {},
            onSync: () {},
          ),
        ),
      ),
    );
    expect(find.text('1 song'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
  });
}
