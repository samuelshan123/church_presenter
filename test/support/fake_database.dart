import 'package:church_presenter/utils/tanglish.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

/// The only synced song in the faked database.
const String kFakeSong = 'ஏகமாய் துதித்திடுவோம்';

/// Stands in for sqflite, which has no database to offer in tests. It answers
/// once [ready] completes, or at once.
void fakeDatabase({bool hasHistory = true, Future<void>? ready}) {
  databaseFactory = databaseFactorySqflitePlugin;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('com.tekartik.sqflite'), (
        call,
      ) async {
        await ready;
        return _answer(call, hasHistory: hasHistory);
      });
}

/// Answers by the table each query reads.
Object? _answer(MethodCall call, {required bool hasHistory}) {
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
        [7],
      ],
    );
  }
  if (sql.contains('list_songs')) return rows([], []);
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
        if (hasHistory) ...[
          ['Psalms', 'சங்கீதம்', 118, 24],
          ['John', 'யோவான்', 3, 16],
        ],
      ],
    );
  }
  if (sql.contains('sync_meta')) {
    return rows(
      ['value'],
      [
        ['$kTanglishVersion'],
      ],
    );
  }
  if (sql.contains('sync_song_detail')) {
    final wanted = [
      for (final argument in arguments['arguments'] as List? ?? const [])
        '$argument'.replaceAll('%', ''),
    ]..remove(''); // Any first letter.
    final key = tanglishKey(kFakeSong);
    return rows(
      ['remote_id', 'title'],
      [
        if (wanted.any((it) => kFakeSong.contains(it) || key.contains(it)))
          ['7', kFakeSong],
      ],
    );
  }
  return rows([], []);
}
