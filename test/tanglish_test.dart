import 'package:church_presenter/utils/tanglish.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool finds(String query, String title) =>
      tanglishKey(title).contains(tanglishQuery(query)!);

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

  test('keeps finding it while the word is being typed', () {
    const words = {
      'நன்றி': 'nandri',
      'கிருபை': 'kirubai',
      'வாழ்த்துகிறோம்': 'vaazhthugirom',
      'மகிமை': 'mahimai',
    };
    words.forEach((title, word) {
      for (var length = 2; length <= word.length; length++) {
        final typed = word.substring(0, length);
        final query = tanglishQuery(typed);
        if (query == null) continue;
        expect(tanglishKey(title), contains(query), reason: typed);
      }
    });
  });

  test('reads a vowel sign typed in two halves', () {
    expect(tanglishKey('போ'), 'po');
    expect(tanglishKey('ப\u0BC7\u0BBE'), 'po');
  });

  test('leaves other searches alone', () {
    expect(tanglishQuery('கண்ணீர்'), isNull);
    expect(tanglishQuery('John 3:16'), isNull);
    expect(tanglishQuery('a'), isNull);
    expect(tanglishQuery('?!'), isNull);
  });
}
