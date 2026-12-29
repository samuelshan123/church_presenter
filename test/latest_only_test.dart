import 'dart:async';

import 'package:church_presenter/utils/latest_only.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catches up with one more run, on the latest text', () async {
    final searches = LatestOnly();
    final searched = <String>[];
    var text = '';
    var answer = Completer<void>();
    void type(String typed) {
      text = typed;
      searches.run(() async {
        searched.add(text);
        await answer.future;
      });
    }

    type('k');
    type('ka');
    type('kan');
    expect(searched, ['k']);
    answer.complete();
    await pumpEventQueue();
    expect(searched, ['k', 'kan']);
  });

  test('works again after a search fails', () async {
    final searches = LatestOnly();
    await expectLater(
      searches.run(() async => throw StateError('no database')),
      throwsStateError,
    );
    var ran = false;
    await searches.run(() async => ran = true);
    expect(ran, isTrue);
  });
}
