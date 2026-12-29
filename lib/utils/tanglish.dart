/// Raise this whenever the letters or rules below change: the database then
/// makes its saved keys again, see `DatabaseHelper`.
const int kTanglishVersion = 1;

/// How [text], in Tamil or English letters, sounds in a simplified spelling
/// that is only good for comparing.
///
/// Everyone spells Tamil differently in English letters, so the rules drop what
/// people disagree on: "kanneer", "kaneer" and "kannir" all give "kanir", and so
/// does கண்ணீர்.
String tanglishKey(String text) {
  var key = _romanise(text).toLowerCase().replaceAll(_notLetters, ' ');
  for (final (from, to) in _rules) {
    key = key.replaceAll(from, to);
  }
  return key.replaceAllMapped(_doubled, (match) => match[1]!);
}

/// The [tanglishKey] to look for when the user types [query], or null if it
/// can't be Tanglish: it has Tamil letters or a number, or is too short.
String? tanglishQuery(String query) {
  if (query.contains(_tamilOrDigit)) return null;
  final key = tanglishKey(query);
  return key.length < 2 ? null : key;
}

final RegExp _tamilOrDigit = RegExp(r'[\u0B80-\u0BFF\d]');
final RegExp _notLetters = RegExp('[^a-z]+');
final RegExp _doubled = RegExp(r'(.)\1+');

/// Applied in this order. Where one spelling has a letter more than another, the
/// letter is added rather than dropped, so that half a word still matches while
/// it is being typed.
final List<(Pattern, String)> _rules = [
  ('chr', 'kr'), // Christhu.
  ('zh', 'l'),
  ('z', 'l'),
  (RegExp('[cs]h?|j'), 's'), // Jebam and sebam, chinna and sinna.
  ('lus', 'luy'), // Hallelujah.
  (RegExp(r'(?<=[aeiou])h(?=[aeiou])'), 'k'), // Mahimai and magimai.
  ('h', ''), // Th, dh, bh and the rest.
  ('d', 't'),
  ('g', 'k'),
  (RegExp('[bf]'), 'p'),
  ('w', 'v'),
  (RegExp('ee+'), 'i'),
  ('oo', 'u'),
  (RegExp('ae|ea'), 'e'),
  (RegExp('[ae]i'), 'a'), // Ummai, ummei and umma.
  (RegExp(r'\bi?ye'), 'e'), // Iyesu and yesu, yen and en.
  (RegExp('(?<=[ae])y(?![aeiou])'), ''), // Thaay and thaai, yesuvey.
  (RegExp(r'\b(?:kn|ns|ny)'), 'n'), // Gnanam, njanam and nyanam.
  ('nr', 'ntr'), // Nanri and nandri.
  ('kr', 'kir'), // Krubai and kirubai.
  ('tm', 'tum'), // Aathma and aathuma.
  ('tram', 'tiram'), // Sthothram and sthothiram.
  (' ', ''),
];

String _romanise(String text) {
  final letters = text
      // The same vowel sign, typed in two halves.
      .replaceAll('\u0BC6\u0BBE', '\u0BCA')
      .replaceAll('\u0BC7\u0BBE', '\u0BCB')
      .replaceAll('ற்ற', 'ட்ர');
  final result = StringBuffer();
  for (var i = 0; i < letters.length; i++) {
    final letter = letters[i];
    final consonant = _consonants[letter];
    if (consonant == null) {
      result.write(_vowels[letter] ?? letter);
      continue;
    }
    result.write(consonant);
    final next = i + 1 < letters.length ? letters[i + 1] : '';
    if (next == '்') {
      i++;
    } else if (!_vowelSigns.contains(next) || next.isEmpty) {
      result.write('a');
    }
  }
  return result.toString();
}

const String _vowelSigns = 'ாிீுூெேைொோௌ';

const Map<String, String> _vowels = {
  'அ': 'a', 'ஆ': 'a', 'இ': 'i', 'ஈ': 'i', 'உ': 'u', 'ஊ': 'u', //
  'எ': 'e', 'ஏ': 'e', 'ஐ': 'ai', 'ஒ': 'o', 'ஓ': 'o', 'ஔ': 'au',
  'ா': 'a', 'ி': 'i', 'ீ': 'i', 'ு': 'u', 'ூ': 'u', //
  'ெ': 'e', 'ே': 'e', 'ை': 'ai', 'ொ': 'o', 'ோ': 'o', 'ௌ': 'au',
};

const Map<String, String> _consonants = {
  'க': 'k', 'ங': 'n', 'ச': 's', 'ஞ': 'n', 'ட': 't', 'ண': 'n', //
  'த': 't', 'ந': 'n', 'ப': 'p', 'ம': 'm', 'ய': 'y', 'ர': 'r',
  'ல': 'l', 'வ': 'v', 'ழ': 'l', 'ள': 'l', 'ற': 'r', 'ன': 'n', //
  'ஜ': 'j', 'ஷ': 's', 'ஸ': 's', 'ஹ': 'h',
};
