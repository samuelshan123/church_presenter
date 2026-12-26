import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'background_preset.dart';
import 'bible_language.dart';

/// What moves on a celebration slide. Names are the wire format, shared with
/// `celebration.js`.
enum SlideEffect {
  confetti('Confetti', HugeIcons.strokeRoundedParty),
  balloons('Balloons', HugeIcons.strokeRoundedBalloons),
  fireworks('Fireworks', HugeIcons.strokeRoundedFireworks),
  snow('Snow', HugeIcons.strokeRoundedSnow),
  sparkles('Sparkles', HugeIcons.strokeRoundedSparkles),
  petals('Petals', HugeIcons.strokeRoundedFlower),
  none('None', HugeIcons.strokeRoundedUnavailable);

  const SlideEffect(this.label, this.icon);

  final String label;
  final List<List<dynamic>> icon;

  /// Effects that can also be fired once, over whatever is on screen.
  static const List<SlideEffect> bursts = [
    confetti,
    balloons,
    fireworks,
    sparkles,
  ];
}

/// How the words arrive when a slide is presented.
enum TextEntrance {
  pop('Pop'),
  rise('Rise'),
  fade('Fade');

  const TextEntrance(this.label);
  final String label;
}

enum PhotoShape {
  circle('Circle'),
  rounded('Rounded');

  const PhotoShape(this.label);
  final String label;
}

/// The words on a slide, in one language.
class SlideText {
  final String heading;
  final String name;
  final String message;

  const SlideText({this.heading = '', this.name = '', this.message = ''});

  SlideText copyWith({String? heading, String? name, String? message}) =>
      SlideText(
        heading: heading ?? this.heading,
        name: name ?? this.name,
        message: message ?? this.message,
      );

  Map<String, dynamic> toJson() => {
    'heading': heading,
    'name': name,
    'message': message,
  };

  factory SlideText.fromJson(Map<String, dynamic> json) => SlideText(
    heading: json['heading'] as String? ?? '',
    name: json['name'] as String? ?? '',
    message: json['message'] as String? ?? '',
  );
}

/// An editable celebration slide. Immutable: editing makes a copy.
class CelebrationSlide {
  final String backgroundId;

  /// The user's own background picture, used instead of [backgroundId].
  final String? backgroundImage;
  final String? photo;
  final PhotoShape photoShape;

  /// Null follows the background, which knows what reads well on it.
  final Color? textColor;
  final SlideEffect effect;

  /// How much of [effect], 10 to 100.
  final int amount;
  final TextEntrance entrance;
  final Map<BibleLanguage, SlideText> texts;

  const CelebrationSlide({
    required this.backgroundId,
    this.backgroundImage,
    this.photo,
    this.photoShape = PhotoShape.circle,
    this.textColor,
    required this.effect,
    this.amount = 50,
    this.entrance = TextEntrance.fade,
    required this.texts,
  });

  BackgroundPreset get background =>
      findBackgroundPreset(backgroundId) ?? kPlainPreset;

  /// Where text goes and its colours. A photo background uses the plain ones.
  BackgroundPreset get layout =>
      backgroundImage == null ? background : kPlainPreset;

  Color get resolvedTextColor => textColor ?? layout.ink;

  SlideText textIn(BibleLanguage language) =>
      texts[language] ?? const SlideText();

  /// Pass a function for nullable fields so they can be cleared.
  CelebrationSlide copyWith({
    String? backgroundId,
    String? Function()? backgroundImage,
    String? Function()? photo,
    PhotoShape? photoShape,
    Color? Function()? textColor,
    SlideEffect? effect,
    int? amount,
    TextEntrance? entrance,
    Map<BibleLanguage, SlideText>? texts,
  }) => CelebrationSlide(
    backgroundId: backgroundId ?? this.backgroundId,
    backgroundImage: backgroundImage != null
        ? backgroundImage()
        : this.backgroundImage,
    photo: photo != null ? photo() : this.photo,
    photoShape: photoShape ?? this.photoShape,
    textColor: textColor != null ? textColor() : this.textColor,
    effect: effect ?? this.effect,
    amount: amount ?? this.amount,
    entrance: entrance ?? this.entrance,
    texts: texts ?? this.texts,
  );

  /// Heading size in hundredths of the slide width: long headings, which
  /// Tamil ones usually are, start smaller so they stay on two lines.
  double headingSize(BibleLanguage language) {
    final length = textIn(language).heading.runes.length;
    final size = length <= 11
        ? 10.0
        : length <= 18
        ? 8.6
        : length <= 27
        ? 6.6
        : 5.2;
    return size * layout.headingScale;
  }

  double nameSize(BibleLanguage language) =>
      layout.nameSize * (textIn(language).name.runes.length > 16 ? 0.8 : 1);

  /// The `metadata` displays get with a `celebration` message. Everything is
  /// resolved here so the display page needs no copy of the presets.
  Map<String, dynamic> toMetadata(BibleLanguage language) {
    final area = layout.textArea;
    return {
      ...textIn(language).toJson(),
      'background': backgroundImage == null
          ? {'preset': background.toPayload()}
          : {'imagePath': backgroundImage},
      'photoPath': photo,
      'photoShape': photoShape.name,
      'effect': effect.name,
      'amount': amount,
      'entrance': entrance.name,
      'layout': {
        'area': [area.left, area.top, area.width, area.height],
        'left': layout.leftAligned,
        'headingSize': headingSize(language),
        'nameSize': nameSize(language),
        'ink': colorToCss(resolvedTextColor),
        'accent': colorToCss(layout.accent),
        'shadow': resolvedTextColor.computeLuminance() >= 0.4,
        'palette': layout.palette.map(colorToCss).toList(),
        'glows': [
          for (final (x, y, radius) in layout.glows) [x, y, radius],
        ],
      },
    };
  }

  /// Saved form. Image paths are the caller's to translate, see
  /// `CelebrationService`.
  Map<String, dynamic> toJson() => {
    'backgroundId': backgroundId,
    'backgroundImage': backgroundImage,
    'photo': photo,
    'photoShape': photoShape.name,
    'textColor': textColor?.toARGB32(),
    'effect': effect.name,
    'amount': amount,
    'entrance': entrance.name,
    'texts': {
      for (final entry in texts.entries) entry.key.name: entry.value.toJson(),
    },
  };

  /// Anything missing or unknown falls back to [defaults], so slides saved by
  /// another version of the app still open.
  factory CelebrationSlide.fromJson(
    Map<String, dynamic> json,
    CelebrationSlide defaults,
  ) {
    final color = json['textColor'] as int?;
    final texts = json['texts'] as Map<String, dynamic>? ?? const {};
    final backgroundId = json['backgroundId'] as String?;
    return CelebrationSlide(
      backgroundId: findBackgroundPreset(backgroundId) == null
          ? defaults.backgroundId
          : backgroundId!,
      backgroundImage: json['backgroundImage'] as String?,
      photo: json['photo'] as String?,
      photoShape:
          PhotoShape.values.asNameMap()[json['photoShape']] ??
          defaults.photoShape,
      textColor: color == null ? null : Color(color),
      effect: SlideEffect.values.asNameMap()[json['effect']] ?? defaults.effect,
      amount: (json['amount'] as int? ?? defaults.amount).clamp(10, 100),
      entrance:
          TextEntrance.values.asNameMap()[json['entrance']] ??
          defaults.entrance,
      texts: {
        for (final language in BibleLanguage.values)
          language: texts[language.name] is Map<String, dynamic>
              ? SlideText.fromJson(texts[language.name] as Map<String, dynamic>)
              : defaults.textIn(language),
      },
    );
  }
}

/// An occasion the user can pick, with the slide it starts from.
class CelebrationOccasion {
  final String id;
  final String label;

  /// Example shown in the empty name field.
  final String nameHint;
  final CelebrationSlide slide;

  const CelebrationOccasion({
    required this.id,
    required this.label,
    this.nameHint = 'Name',
    required this.slide,
  });
}

/// The year a "Happy New Year" slide made today is for.
int upcomingNewYear(DateTime now) => now.month >= 7 ? now.year + 1 : now.year;

/// Verses are quoted from the bundled KJV and Tamil Bibles. Names start empty
/// on purpose: a sample name could end up in front of the congregation.
List<CelebrationOccasion> celebrationOccasions(DateTime now) => [
  const CelebrationOccasion(
    id: 'birthday',
    label: 'Birthday',
    nameHint: 'Who is it for?',
    slide: CelebrationSlide(
      backgroundId: 'party',
      effect: SlideEffect.confetti,
      entrance: TextEntrance.pop,
      texts: {
        BibleLanguage.english: SlideText(
          heading: 'Happy Birthday',
          message: 'The LORD bless thee, and keep thee.\nNumbers 6:24',
        ),
        BibleLanguage.tamil: SlideText(
          heading: 'பிறந்தநாள் வாழ்த்துக்கள்',
          message:
              'கர்த்தர் உன்னை ஆசீர்வதித்து, உன்னைக் காக்கக்கடவர்.\n'
              'எண்ணாகமம் 6:24',
        ),
      },
    ),
  ),
  const CelebrationOccasion(
    id: 'christmas',
    label: 'Christmas',
    slide: CelebrationSlide(
      backgroundId: 'bethlehem',
      effect: SlideEffect.snow,
      texts: {
        BibleLanguage.english: SlideText(
          heading: 'Merry Christmas',
          name: 'Christ is born',
          message:
              'For unto us a child is born, unto us a son is given.\n'
              'Isaiah 9:6',
        ),
        BibleLanguage.tamil: SlideText(
          heading: 'கிறிஸ்துமஸ் வாழ்த்துக்கள்',
          name: 'கிறிஸ்து பிறந்தார்',
          message:
              'நமக்கு ஒரு பாலகன் பிறந்தார்; நமக்கு ஒரு குமாரன் கொடுக்கப்பட்டார்.\n'
              'ஏசாயா 9:6',
        ),
      },
    ),
  ),
  CelebrationOccasion(
    id: 'newyear',
    label: 'New Year',
    nameHint: 'Year',
    slide: CelebrationSlide(
      backgroundId: 'midnight',
      effect: SlideEffect.fireworks,
      amount: 60,
      entrance: TextEntrance.rise,
      texts: {
        BibleLanguage.english: SlideText(
          heading: 'Happy New Year',
          name: '${upcomingNewYear(now)}',
          message: 'Thou crownest the year with thy goodness.\nPsalms 65:11',
        ),
        BibleLanguage.tamil: SlideText(
          heading: 'புத்தாண்டு வாழ்த்துக்கள்',
          name: '${upcomingNewYear(now)}',
          message:
              'வருஷத்தை உம்முடைய நன்மையால் முடிசூட்டுகிறீர்.\n'
              'சங்கீதம் 65:11',
        ),
      },
    ),
  ),
  const CelebrationOccasion(
    id: 'easter',
    label: 'Easter',
    slide: CelebrationSlide(
      backgroundId: 'sunrise',
      effect: SlideEffect.sparkles,
      entrance: TextEntrance.rise,
      texts: {
        BibleLanguage.english: SlideText(
          heading: 'He is risen',
          name: 'Happy Easter',
          message: 'He is not here: for he is risen, as he said.\nMatthew 28:6',
        ),
        BibleLanguage.tamil: SlideText(
          heading: 'உயிர்த்தெழுந்தார்',
          name: 'ஈஸ்டர் வாழ்த்துக்கள்',
          message:
              'அவர் இங்கே இல்லை; தாம் சொன்னபடியே உயிர்த்தெழுந்தார்.\n'
              'மத்தேயு 28:6',
        ),
      },
    ),
  ),
  const CelebrationOccasion(
    id: 'wedding',
    label: 'Anniversary',
    nameHint: 'Names of the couple',
    slide: CelebrationSlide(
      backgroundId: 'garden',
      effect: SlideEffect.petals,
      texts: {
        BibleLanguage.english: SlideText(
          heading: 'Happy Anniversary',
          message: 'Charity never faileth.\n1 Corinthians 13:8',
        ),
        BibleLanguage.tamil: SlideText(
          heading: 'திருமண நாள் வாழ்த்துக்கள்',
          message: 'அன்பு ஒருக்காலும் ஒழியாது.\n1 கொரிந்தியர் 13:8',
        ),
      },
    ),
  ),
  const CelebrationOccasion(
    id: 'baptism',
    label: 'Baptism',
    nameHint: 'Who is being baptized?',
    slide: CelebrationSlide(
      backgroundId: 'river',
      effect: SlideEffect.sparkles,
      entrance: TextEntrance.rise,
      texts: {
        BibleLanguage.english: SlideText(
          heading: 'Baptism Day',
          message:
              'For as many of you as have been baptized into Christ have put '
              'on Christ.\nGalatians 3:27',
        ),
        BibleLanguage.tamil: SlideText(
          heading: 'ஞானஸ்நான வாழ்த்துக்கள்',
          message:
              'கிறிஸ்துவுக்குள்ளாக, ஞானஸ்நானம் பெற்றவர்கள் எத்தனைபேரோ '
              'அத்தனைபேரும் கிறிஸ்துவைத் தரித்துக்கொண்டீர்களே.\n'
              'கலாத்தியர் 3:27',
        ),
      },
    ),
  ),
  const CelebrationOccasion(
    id: 'harvest',
    label: 'Harvest',
    slide: CelebrationSlide(
      backgroundId: 'harvest',
      effect: SlideEffect.petals,
      amount: 40,
      entrance: TextEntrance.rise,
      texts: {
        BibleLanguage.english: SlideText(
          heading: 'Harvest Festival',
          name: 'Give thanks',
          message: 'Then shall the earth yield her increase.\nPsalms 67:6',
        ),
        BibleLanguage.tamil: SlideText(
          heading: 'அறுப்பின் பண்டிகை',
          name: 'ஸ்தோத்திரம்',
          message: 'பூமி தன் பலனைத் தரும்.\nசங்கீதம் 67:6',
        ),
      },
    ),
  ),
  const CelebrationOccasion(
    id: 'welcome',
    label: 'Welcome',
    slide: CelebrationSlide(
      backgroundId: 'glass',
      effect: SlideEffect.sparkles,
      amount: 30,
      texts: {
        BibleLanguage.english: SlideText(
          heading: 'Welcome',
          name: 'We are glad you are here',
          message:
              'I was glad when they said unto me, Let us go into the house of '
              'the LORD.\nPsalms 122:1',
        ),
        BibleLanguage.tamil: SlideText(
          heading: 'நல்வரவு',
          name: 'உங்களை அன்புடன் வரவேற்கிறோம்',
          message:
              'கர்த்தருடைய ஆலயத்திற்குப் போவோம் வாருங்கள் என்று எனக்கு '
              'அவர்கள் சொன்னபோது மகிழ்ச்சியாயிருந்தேன்.\nசங்கீதம் 122:1',
        ),
      },
    ),
  ),
  const CelebrationOccasion(
    id: 'blank',
    label: 'Start blank',
    slide: CelebrationSlide(
      backgroundId: 'plain',
      effect: SlideEffect.none,
      texts: {
        BibleLanguage.english: SlideText(heading: 'Your heading'),
        BibleLanguage.tamil: SlideText(heading: 'உங்கள் தலைப்பு'),
      },
    ),
  ),
];
