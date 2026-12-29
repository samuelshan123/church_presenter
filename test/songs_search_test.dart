import 'package:church_presenter/views/features/songs/screens/browse_songs_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'support/fake_database.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    fakeDatabase();
  });

  testWidgets('the Songs page searches every song', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: BrowseSongsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('Search Songs'), findsOneWidget);

    Future<void> search(String query) async {
      await tester.enterText(find.byType(TextField), query);
      await tester.pumpAndSettle();
    }

    await search('egamaai thuthi');
    expect(find.text(kFakeSong), findsOneWidget);
    expect(find.text('1 song'), findsOneWidget);
    // The wrong vowel.
    await search('igamaai');
    expect(find.text(kFakeSong), findsOneWidget);
    expect(find.text('Closest songs'), findsOneWidget);
    await search('nothing has this name');
    expect(find.text('No songs found'), findsOneWidget);
    await search('ஏகமாய்');
    expect(find.text(kFakeSong), findsOneWidget);
  });
}
