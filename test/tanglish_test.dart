import 'package:church_presenter/db/title_search.dart';
import 'package:church_presenter/utils/tanglish.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/title_matcher.dart';

void main() {
  bool finds(String query, String title) =>
      sqlFinds(TitleSearch(query).where, title);

  test('finds a title however it is spelt', () {
    const spellings = {
      'கண்ணீர் என்று மாறுமோ': [
        'kanneer endru',
        'kaneer enru',
        'kannir endru maarumo',
      ],
      'அகிலத்தைப் படைத்து': ['agilathai padaithu', 'akilaththai padaiththu'],
      'உங்க கிருபையினாலே': ['unga kirubaiyinale', 'unga krubaiyinaale'],
      'இயேசுவே நீர் பரிசுத்தர்': ['yesuve', 'iyesuve', 'yesuvey neer'],
      'என் ஆத்துமாவே என் உள்ளமே': ['en aathumave', 'yen athmave'],
      'ஸ்தோத்திரம் பண்ண': ['sthothiram', 'stothram'],
      'உம்மை போல': ['ummai pola', 'ummaipola', 'ummei pola'],
      'மகிமை நிறைந்தவரே': ['magimai', 'makimai', 'mahimai'],
      'வாழ்த்துகிறோம் வணங்குகிறோம்': ['vaazhthugirom', 'valthukirom'],
      'ஜெபம் கேளும் தகப்பனே': ['jebam', 'sebam', 'jepam kelum'],
      'நன்றி இயேசுவே': ['nandri', 'nanri', 'nantri yesuve'],
      'கிறிஸ்து ராஜா': ['christhu', 'kristhu raja', 'kiristhu'],
      'ஞானம் தன் வீட்டை': ['gnanam', 'njanam', 'nyanam'],
      'ஓ அல்லேலூயா': ['hallelujah', 'alleluya'],
      'வெற்றி சிறந்தார்': ['vetri', 'vettri'],
      'ஏகமாய் துதித்திடுவோம்': ['ekamaai', 'egamai thuthi', 'yegamaay thudhi'],
    };
    spellings.forEach((title, queries) {
      for (final query in queries) {
        expect(finds(query, title), isTrue, reason: '$query: $title');
      }
    });
    expect(finds('thuthi', 'கண்ணீர் என்று மாறுமோ'), isFalse);
  });

  test('keeps finding it while it is being typed', () {
    const typed = {
      'கண்ணீர் என்று மாறுமோ': [
        'kanneer endru',
        'kanneer maarumo',
        'கண்ணீர் மாறுமோ',
      ],
      'நன்றி இயேசுவே': ['nandri yesuvey', 'nanri iyesuve'],
      'உங்க கிருபையினாலே': ['kirubaiyinaale', 'krubai unga'],
      'வாழ்த்துகிறோம் வணங்குகிறோம்': ['vaazhthugirom', 'vanangugirom'],
      'போற்றி துதிப்போம்': ['pootri thudhippom', 'potri'],
      'கிறிஸ்து ராஜா': ['christhu raja'],
      'ஸ்தோத்திரம் பண்ண': ['sthothram panna'],
      'மகிமை நிறைந்தவரே': ['mahimai', 'niraindhavarae'],
    };
    typed.forEach((title, queries) {
      for (final query in queries) {
        for (var length = 1; length <= query.length; length++) {
          final half = query.substring(0, length);
          expect(finds(half, title), isTrue, reason: '"$half": $title');
        }
      }
    });
  });

  test('needs every word, and short ones to start a word', () {
    const title = 'கண்ணீர் என்று மாறுமோ';
    expect(finds('maarumo kanneer', title), isTrue);
    expect(finds('kanneer thuthi', title), isFalse);
    expect(finds('ma', title), isTrue);
    expect(finds('ru', title), isFalse);
  });

  test('finds the closest titles despite a wrong vowel', () {
    bool isClose(String query, String title) =>
        switch (TitleSearch.close(query)) {
          null => false,
          final search => sqlFinds(search.where, title),
        };
    const title = 'கண்ணீர் என்று மாறுமோ';
    expect(finds('kannaar endru', title), isFalse);
    expect(isClose('kannaar endru', title), isTrue);
    expect(isClose('thuthi', title), isFalse);
    // Too little to go by.
    expect(TitleSearch.close('ye'), isNull);
    expect(TitleSearch.close('John 3:16'), isNull);
  });

  test('reads a vowel sign typed in two halves', () {
    expect(tanglishSounds('போ'), ['po']);
    expect(tanglishSounds('ப\u0BC7\u0BBE'), ['po']);
  });

  test('takes numbers and signs as they are', () {
    expect(finds('100%', '100% நன்றி'), isTrue);
    expect(finds('100%', '1000 நன்றி'), isTrue);
    expect(finds('_', 'நன்றி'), isFalse);
    expect(finds('?!', 'நன்றி'), isFalse);
  });

  test('looks in the lyrics once there is enough to look for', () {
    expect(TitleSearch('la').inLyrics, isNull);
    expect(TitleSearch('lord').inLyrics?.args, ['%lord%']);
    expect(TitleSearch('நீ').inLyrics?.args, ['%நீ%']);
  });
}
