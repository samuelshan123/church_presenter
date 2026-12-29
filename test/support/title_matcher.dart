import 'package:church_presenter/db/title_search.dart';
import 'package:church_presenter/utils/tanglish.dart';

/// Whether SQLite would find [title] with [condition], which tests can't ask it.
/// Reads only what `TitleSearch` writes: LIKE, and AND or OR in brackets.
bool sqlFinds(SqlPart condition, String title) {
  final values = {'title': title, 'tanglish': tanglishKey(title)};
  var next = 0;
  var sql = condition.sql.replaceAllMapped(
    RegExp(r"(\w+) LIKE \? ESCAPE '\\'"),
    (like) =>
        _like(condition.args[next++]).hasMatch(values[like[1]]!) ? '1' : '0',
  );
  final innermost = RegExp(r'\(([^()]*)\)');
  while (sql.contains(innermost)) {
    sql = sql.replaceAllMapped(innermost, (group) {
      final inside = group[1]!;
      final isTrue = inside.contains(' AND ')
          ? !inside.contains('0')
          : inside.contains('1');
      return isTrue ? '1' : '0';
    });
  }
  return switch (sql) {
    '1' => true,
    '0' => false,
    _ => throw FormatException('Not understood', sql),
  };
}

RegExp _like(String pattern) => RegExp(
  '^${pattern.replaceAllMapped(RegExp(r'\\(.)|([%_])|(.)', dotAll: true), (part) => switch (part[2]) {
    '%' => '.*',
    '_' => '.',
    _ => RegExp.escape(part[1] ?? part[3]!),
  })}\$',
  caseSensitive: false,
  dotAll: true,
);
