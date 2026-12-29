import '../utils/tanglish.dart';

/// A piece of SQL and the values for its question marks.
typedef SqlPart = ({String sql, List<String> args});

/// Finds songs by their `title` and `tanglish` columns while the user types.
///
/// Every word has to be in the title, but in any order and with others between
/// them. Each letter typed should only shorten the list, so the last word also
/// matches as what it could still turn into, see [otherSounds].
class TitleSearch {
  /// Which songs match.
  final SqlPart where;

  /// A number to sort by, with the lowest for the best match.
  final SqlPart rank;

  /// Which songs have the query in their lyrics, or null if it is too short to
  /// mean anything there.
  final SqlPart? inLyrics;

  const TitleSearch._(this.where, this.rank, [this.inLyrics]);

  factory TitleSearch(String query) {
    final text = query.trim();
    final words = _wordsOf(text);
    final starts = _like('title', '${_escape(text)}%');
    final inLyrics = text.length > 2 || text.contains(_tamil)
        ? _like('lyrics', '%${_escape(text)}%')
        : null;
    if (words.isEmpty) {
      return TitleSearch._(_like('title', '%${_escape(text)}%'), starts);
    }

    final where = _all([for (final word in words) word.isIn]);
    final sounds = [for (final word in words) ?word.sound];
    if (sounds.length < words.length) {
      return TitleSearch._(where, starts, inLyrics);
    }

    final before = sounds.sublist(0, sounds.length - 1);
    final joined = joinSounds(sounds);
    return TitleSearch._(
      where,
      _firstOf([
        starts,
        _like('tanglish', '$joined%'),
        _any([
          for (final other in words.last.others)
            _like('tanglish', '${joinSounds([...before, other])}%'),
        ]),
        _like('tanglish', '% ${sounds.join(' ')}%'),
        _all([for (final word in words) word.startsOne]),
        where,
      ]),
      inLyrics,
    );
  }

  /// For when nothing matches [query]: compares only the consonants, as most
  /// spelling mistakes are in the vowels. Null if there are too few to go by.
  static TitleSearch? close(String query) {
    final words = _wordsOf(query);
    if (words.any((word) => word.sound == null)) return null;
    final consonants = [
      for (final word in words)
        if (consonantsOf(word.sound!) case final it when it.length > 1) it,
    ];
    if (consonants.isEmpty) return null;
    return TitleSearch._(
      _all([for (final it in consonants) _like('tanglish', '%-$it%')]),
      _firstOf([_like('tanglish', '% -${consonants.join('-')}%')]),
    );
  }

  static List<_Word> _wordsOf(String query) {
    final words = query.split(_betweenWords)..removeWhere((it) => it.isEmpty);
    return [
      for (final (index, word) in words.indexed)
        _Word(word, isLast: index == words.length - 1),
    ];
  }
}

final RegExp _betweenWords = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);
final RegExp _tamil = RegExp(r'[\u0B80-\u0BFF]');

class _Word {
  final String text;

  /// Null if it has a number, or letters that are neither Tamil nor English.
  final String? sound;
  final Set<String> others;

  const _Word._(this.text, this.sound, this.others);

  factory _Word(String text, {required bool isLast}) {
    final sound = text.contains(RegExp(r'\p{N}', unicode: true))
        ? ''
        : joinSounds(tanglishSounds(text));
    if (sound.isEmpty) return _Word._(text, null, const {});
    return _Word._(text, sound, otherSounds(text, isHalfTyped: isLast));
  }

  SqlPart get _asTyped => _like('title', '%${_escape(text)}%');

  /// One or two letters are in nearly every title, so those have to start a
  /// word.
  SqlPart get isIn => _any([
    if (sound == null || text.contains(_tamil)) _asTyped,
    for (final it in [?sound, ...others])
      _like('tanglish', it.length > 2 ? '%$it%' : '% $it%'),
  ]);

  SqlPart get startsOne => _any([
    for (final it in [?sound, ...others]) _like('tanglish', '% $it%'),
  ]);
}

String _escape(String text) =>
    text.replaceAllMapped(RegExp(r'[\\%_]'), (match) => '\\${match[0]}');

SqlPart _like(String column, String pattern) =>
    (sql: "$column LIKE ? ESCAPE '\\'", args: [pattern]);

SqlPart _any(List<SqlPart> parts) => _join(parts, ' OR ', ifEmpty: '0');

SqlPart _all(List<SqlPart> parts) => _join(parts, ' AND ', ifEmpty: '1');

SqlPart _join(List<SqlPart> parts, String between, {required String ifEmpty}) =>
    (
      sql: parts.isEmpty
          ? ifEmpty
          : '(${[for (final part in parts) part.sql].join(between)})',
      args: [for (final part in parts) ...part.args],
    );

/// The position in [parts] of the first one that is true.
SqlPart _firstOf(List<SqlPart> parts) => (
  sql: [
    'CASE',
    for (final (index, part) in parts.indexed) 'WHEN ${part.sql} THEN $index',
    'ELSE ${parts.length} END',
  ].join(' '),
  args: [for (final part in parts) ...part.args],
);
