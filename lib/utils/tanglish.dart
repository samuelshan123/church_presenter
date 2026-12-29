/// Raise this whenever the letters or rules below change, or what [tanglishKey]
/// saves: the database then makes its saved keys again, see `DatabaseHelper`.
const int kTanglishVersion = 2;

/// How a title, in Tamil or English letters, sounds in a simplified spelling
/// that is only good for searching; see [tanglishSounds].
///
/// It has the title as one word, then word by word, then the consonants of each
/// word: "kanirentru kanir entru -knr-ntr". So a search can look for words
/// typed together, for the start of a word (" entru"), and for a word with the
/// wrong vowels ("-ntr").
String tanglishKey(String title) {
  final sounds = tanglishSounds(title);
  return [
    joinSounds(sounds),
    ...sounds,
    [for (final sound in sounds) '-${consonantsOf(sound)}'].join(),
  ].join(' ');
}

/// How each word of [text] sounds.
///
/// Everyone spells Tamil differently in English letters, so the rules drop what
/// people disagree on: "kanneer", "kaneer" and "kannir" all give "kanir", and so
/// does கண்ணீர்.
List<String> tanglishSounds(String text) {
  var key = _romanise(text).toLowerCase().replaceAll(_notLetters, ' ');
  for (final (from, to) in _rules) {
    key = key.replaceAll(from, to);
  }
  return [
    for (final word in key.split(' '))
      if (word.isNotEmpty) _squeeze(word),
  ];
}

/// [sounds] as one word, for people who leave out the spaces.
String joinSounds(List<String> sounds) => _squeeze(sounds.join());

String consonantsOf(String sound) => sound.replaceAll(RegExp('[aeiouy]'), '');

/// What else the typed [word] could be, apart from how it sounds in
/// [tanglishSounds]: "oo" is a long "o" to some people, as in "pootri".
///
/// If it [isHalfTyped], also what it could still turn into: "kanne" is "kane",
/// but one more "e" makes it "kani". Without these a song would leave the list
/// and come back while its name is being typed.
Set<String> otherSounds(String word, {required bool isHalfTyped}) {
  final sound = tanglishSounds(word).join();
  final long = word.toLowerCase().replaceAll('oo', 'o');
  final others = {tanglishSounds(long).join()};
  if (isHalfTyped && word.contains(RegExp(r'[a-zA-Z]$'))) {
    for (final spelling in {word, long}) {
      final now = tanglishSounds(spelling).join();
      for (final next in _nextLetters) {
        final ahead = tanglishSounds(spelling + next).join();
        if (!ahead.startsWith(now)) others.add(ahead);
      }
    }
  }
  return others..removeAll({sound, ''});
}

/// The letters that can change the sound of the ones before them in [_rules].
const List<String> _nextLetters = [
  'e', 'o', 'i', 'a', 'ye', //
  'r', 'hr', 'm', 'am',
];

String _squeeze(String text) =>
    text.replaceAllMapped(_doubled, (match) => match[1]!);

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
