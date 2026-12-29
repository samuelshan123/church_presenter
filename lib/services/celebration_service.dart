import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/bible_language.dart';
import '../models/celebration.dart';
import 'bible_language_service.dart';
import 'server_service.dart';

/// A slide as it was presented, in the language it was presented in.
typedef LiveCelebration = ({CelebrationSlide slide, BibleLanguage language});

/// Celebration slides (birthday, Christmas, ...): the user's edits, which are
/// remembered per occasion, and what is on the displays right now.
///
/// Editing never touches the displays. They change only on [present].
class CelebrationService extends ChangeNotifier {
  CelebrationService({
    required ServerService serverService,
    required BibleLanguageService languageService,
  }) : _server = serverService,
       _languageService = languageService {
    // "Is it on screen?" and the language live in those services.
    _server.addListener(notifyListeners);
    _languageService.addListener(notifyListeners);
    _load();
  }

  static const String _keySlides = 'celebration_slides';
  static const String _keySaved = 'celebration_saved_slides';
  static const String _imageDirectory = 'celebrations';

  final ServerService _server;
  final BibleLanguageService _languageService;

  final List<CelebrationOccasion> occasions = celebrationOccasions(
    DateTime.now(),
  );

  /// Slides the user saved under a name, newest first. Each works like an
  /// occasion of its own, so all the methods here take them too.
  List<CelebrationOccasion> get savedSlides => List.unmodifiable(_saved);
  List<CelebrationOccasion> _saved = [];

  /// Slides by occasion id: every saved one, and the occasions the user has
  /// edited. An occasion not in here is untouched.
  final Map<String, CelebrationSlide> _edited = {};

  /// What was last presented, to tell whether the editor has moved on.
  String? _presentedId;
  String? _presentedSlide;
  LiveCelebration? _live;

  /// The slide [present] covered up, put back by [stop].
  PresentedSlide? _covered;

  /// Ready-made words follow the Bible language.
  BibleLanguage get language => _languageService.language;

  CelebrationSlide slideFor(CelebrationOccasion occasion) =>
      _edited[occasion.id] ?? occasion.slide;

  bool isEdited(CelebrationOccasion occasion) =>
      _edited.containsKey(occasion.id);

  bool isSaved(CelebrationOccasion occasion) =>
      _saved.any((saved) => saved.id == occasion.id);

  /// The current name, for a screen that was opened before a [rename].
  String labelFor(CelebrationOccasion occasion) => _saved
      .firstWhere((saved) => saved.id == occasion.id, orElse: () => occasion)
      .label;

  // ---------------------------------------------------------------- display

  /// Whether displays are showing a celebration slide. False as soon as
  /// another screen presents a song, verse or image over it.
  bool get isLive =>
      _server.isRunning &&
      _presentedId != null &&
      _server.currentSlide.type == 'celebration';

  /// The slide on the displays, without any edits made since it was presented.
  LiveCelebration? get liveSlide => isLive ? _live : null;

  bool isOnScreen(CelebrationOccasion occasion) =>
      isLive && _presentedId == occasion.id;

  bool hasUnsentChanges(CelebrationOccasion occasion) =>
      isOnScreen(occasion) && _presentedSlide != _encode(slideFor(occasion));

  /// Shows [occasion] on every display, starting the presenter if needed.
  /// Returns false if the presenter could not start.
  Future<bool> present(CelebrationOccasion occasion) async {
    if (!_server.isRunning && !await _server.startServer()) return false;

    if (_server.currentSlide.type != 'celebration') {
      _covered = _server.currentSlide;
    }
    final slide = slideFor(occasion);
    final text = slide.textIn(language);
    _presentedId = occasion.id;
    _presentedSlide = _encode(slide);
    _live = (slide: slide, language: language);
    _server.sendMessage(
      [
        text.heading,
        text.name,
        text.message,
      ].where((line) => line.isNotEmpty).join('\n'),
      'celebration',
      {
        ...slide.toMetadata(language),
        // Displays play the entrance once per id, not on every re-broadcast.
        'playId': DateTime.now().microsecondsSinceEpoch,
      },
    );
    return true;
  }

  /// Takes the celebration off and brings back what was showing before it.
  void stop() {
    if (!isLive) return;
    final covered = _covered;
    _covered = null;
    _presentedId = null;
    _presentedSlide = null;
    _server.sendMessage(
      covered?.content ?? '',
      covered?.type ?? 'text',
      covered?.metadata,
    );
  }

  /// Fires [effect] once over whatever the displays are showing.
  void fire(SlideEffect effect) => _server.sendBurst(effect.name);

  String _encode(CelebrationSlide slide) =>
      jsonEncode(slide.toMetadata(language));

  // ---------------------------------------------------------------- editing

  void update(CelebrationOccasion occasion, CelebrationSlide slide) {
    _edited[occasion.id] = slide;
    notifyListeners();
    _save();
  }

  /// The user's own words stay the same whatever the Bible language is.
  void updateText(CelebrationOccasion occasion, SlideText text) => update(
    occasion,
    slideFor(occasion).copyWith(
      texts: {for (final language in BibleLanguage.values) language: text},
    ),
  );

  /// Forgets the user's edits and pictures for [occasion].
  Future<void> reset(CelebrationOccasion occasion) async {
    _edited.remove(occasion.id);
    notifyListeners();
    await _save();
    await _deleteUnusedImages();
  }

  // ----------------------------------------------------------- saved slides

  /// Saves a copy of [occasion] as it looks now, called [label], and returns
  /// it. Later edits to the copy are kept as they are made, like any other.
  CelebrationOccasion saveAs(CelebrationOccasion occasion, String label) {
    final copy = CelebrationOccasion(
      id: 'saved_${DateTime.now().microsecondsSinceEpoch}',
      label: label,
      nameHint: occasion.nameHint,
      slide: slideFor(occasion),
    );
    _saved = [copy, ..._saved];
    if (isOnScreen(occasion)) _presentedId = copy.id;
    // Also fixes ready-made words in the language they are in now.
    updateText(copy, copy.slide.textIn(language));
    return copy;
  }

  void rename(CelebrationOccasion occasion, String label) {
    _saved = [
      for (final saved in _saved)
        saved.id == occasion.id
            ? CelebrationOccasion(
                id: saved.id,
                label: label,
                nameHint: saved.nameHint,
                slide: saved.slide,
              )
            : saved,
    ];
    notifyListeners();
    _save();
  }

  /// Displays keep showing a deleted slide until the user taps Stop.
  Future<void> delete(CelebrationOccasion occasion) {
    _saved = [
      for (final saved in _saved)
        if (saved.id != occasion.id) saved,
    ];
    return reset(occasion);
  }

  /// Keeps a picked [image] for [occasion], beside the text or, with
  /// [asBackground], behind it. Returns false if it could not be saved.
  Future<bool> setImage(
    CelebrationOccasion occasion,
    File image, {
    required bool asBackground,
  }) async {
    try {
      final directory = await _imagesDirectory();
      final kind = asBackground ? 'background' : 'photo';
      final saved = await image.copy(
        path.join(
          directory.path,
          '${occasion.id}_${kind}_${DateTime.now().millisecondsSinceEpoch}'
          '${path.extension(image.path)}',
        ),
      );
      final slide = slideFor(occasion);
      update(
        occasion,
        asBackground
            ? slide.copyWith(backgroundImage: () => saved.path)
            : slide.copyWith(photo: () => saved.path),
      );
      await _deleteUnusedImages();
      return true;
    } catch (e) {
      debugPrint('Could not save celebration image: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------- storage

  Future<Directory> _imagesDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    return Directory(
      path.join(documents.path, _imageDirectory),
    ).create(recursive: true);
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keySlides);
    if (saved == null) return;
    try {
      final slides = jsonDecode(saved) as Map<String, dynamic>;
      final directory = await _imagesDirectory();

      // Only file names are saved: iOS moves the documents folder on every
      // app update, so a stored full path would stop working.
      String? restore(String? name) {
        if (name == null) return null;
        final file = File(path.join(directory.path, name));
        return file.existsSync() ? file.path : null;
      }

      final names = jsonDecode(prefs.getString(_keySaved) ?? '[]') as List;
      _saved = [
        ..._saved,
        for (final name in names.cast<Map<String, dynamic>>())
          CelebrationOccasion(
            id: name['id'] as String,
            label: name['label'] as String,
            nameHint: name['nameHint'] as String,
            slide: occasions.last.slide, // Blank. The real one is in slides.
          ),
      ];

      for (final occasion in [..._saved, ...occasions]) {
        final json = slides[occasion.id];
        // Something edited while this was loading is newer than the save.
        if (json is! Map<String, dynamic> || isEdited(occasion)) continue;
        final slide = CelebrationSlide.fromJson(json, occasion.slide);
        _edited[occasion.id] = slide.copyWith(
          photo: () => restore(slide.photo),
          backgroundImage: () => restore(slide.backgroundImage),
        );
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Could not load celebration slides: $e');
    }
  }

  Future<void> _save() async {
    String? fileName(String? file) => file == null ? null : path.basename(file);

    final json = jsonEncode({
      for (final MapEntry(key: id, value: slide) in _edited.entries)
        id: slide
            .copyWith(
              photo: () => fileName(slide.photo),
              backgroundImage: () => fileName(slide.backgroundImage),
            )
            .toJson(),
    });
    final names = jsonEncode([
      for (final saved in _saved)
        {'id': saved.id, 'label': saved.label, 'nameHint': saved.nameHint},
    ]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySlides, json);
    await prefs.setString(_keySaved, names);
  }

  /// Deletes pictures no slide uses. A picture that is on the displays stays,
  /// because one that reconnects will ask for it again.
  Future<void> _deleteUnusedImages() async {
    try {
      final onScreen = _presentedSlide ?? '';
      final used = {
        for (final slide in _edited.values) ...[
          slide.photo,
          slide.backgroundImage,
        ],
      };
      final directory = await _imagesDirectory();
      await for (final file in directory.list()) {
        final name = path.basename(file.path);
        if (!used.contains(file.path) && !onScreen.contains(name)) {
          await file.delete();
        }
      }
    } catch (e) {
      debugPrint('Could not tidy celebration images: $e');
    }
  }

  @override
  void dispose() {
    _server.removeListener(notifyListeners);
    _languageService.removeListener(notifyListeners);
    super.dispose();
  }
}
