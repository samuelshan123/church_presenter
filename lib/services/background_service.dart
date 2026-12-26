import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;

import '../models/background_preset.dart';

enum DisplayType {
  fullscreen('Fullscreen'),
  portrait('Portrait'),
  landscape('Landscape');

  final String label;
  const DisplayType(this.label);
}

class BackgroundService extends ChangeNotifier {
  static const String _keyImagePath = 'background_image_path';
  static const String _keyDisplayType = 'background_display_type';
  static const String _keyPreset = 'background_preset';
  static const String _keyCustomPresets = 'background_custom_presets';

  String? _imagePath;
  DisplayType _displayType = DisplayType.fullscreen;
  BackgroundPreset? _preset;
  List<BackgroundPreset> _customPresets = [];

  /// The photo behind the slides, or null while a [preset] is used instead.
  String? get imagePath => _preset == null ? _imagePath : null;
  DisplayType get displayType => _displayType;
  bool get hasImage => imagePath != null && imagePath!.isNotEmpty;

  /// The ready-made background in use. It takes the place of the photo, which
  /// stays saved so the user can switch back with [useSavedImage].
  BackgroundPreset? get preset => _preset;

  /// Colours the user saved, newest first. Celebration slides offer them too.
  List<BackgroundPreset> get customPresets => List.unmodifiable(_customPresets);

  /// The user's photo, whether or not it is showing.
  String? get savedImagePath =>
      _imagePath != null && _imagePath!.isNotEmpty ? _imagePath : null;

  BackgroundService() {
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    _imagePath = prefs.getString(_keyImagePath);
    final displayTypeIndex = prefs.getInt(_keyDisplayType) ?? 0;
    _displayType = DisplayType.values[displayTypeIndex];
    _preset = findBackgroundPreset(prefs.getString(_keyPreset));
    _customPresets = [
      for (final id in prefs.getStringList(_keyCustomPresets) ?? <String>[])
        ?findBackgroundPreset(id),
    ];
    notifyListeners();
  }

  Future<String?> saveImage(File imageFile) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final backgroundsDir = Directory(path.join(appDir.path, 'backgrounds'));

      if (!await backgroundsDir.exists()) {
        await backgroundsDir.create(recursive: true);
      }

      final fileName =
          'background_${DateTime.now().millisecondsSinceEpoch}${path.extension(imageFile.path)}';
      final savedPath = path.join(backgroundsDir.path, fileName);

      await imageFile.copy(savedPath);

      // Delete old image if exists
      if (_imagePath != null && _imagePath!.isNotEmpty) {
        final oldFile = File(_imagePath!);
        if (await oldFile.exists()) {
          await oldFile.delete();
        }
      }

      _imagePath = savedPath;
      _preset = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyPreset);
      await prefs.setString(_keyImagePath, savedPath);
      notifyListeners();

      return savedPath;
    } catch (e) {
      print('❌ Error saving background image: $e');
      return null;
    }
  }

  Future<void> setPreset(BackgroundPreset preset) async {
    _preset = preset;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPreset, preset.id);
  }

  /// Saves [color] among the user's own backgrounds and returns its preset.
  Future<BackgroundPreset> addCustomPreset(Color color) async {
    final preset = BackgroundPreset.custom(color);
    await _saveCustomPresets([
      preset,
      ..._customPresets.where((saved) => saved.id != preset.id),
    ]);
    return preset;
  }

  /// Forgets a saved colour. Whatever is using it keeps it.
  Future<void> removeCustomPreset(BackgroundPreset preset) =>
      _saveCustomPresets([
        ..._customPresets.where((saved) => saved.id != preset.id),
      ]);

  Future<void> _saveCustomPresets(List<BackgroundPreset> presets) async {
    _customPresets = presets;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyCustomPresets, [
      for (final preset in presets) preset.id,
    ]);
  }

  /// Goes back from a preset to the user's photo.
  Future<void> useSavedImage() async {
    _preset = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyPreset);
  }

  /// Removes the background altogether, photo and preset.
  Future<void> clear() async {
    if (_imagePath != null && _imagePath!.isNotEmpty) {
      final file = File(_imagePath!);
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (e) {
          print('❌ Error deleting background image: $e');
        }
      }
    }

    _imagePath = null;
    _preset = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyImagePath);
    await prefs.remove(_keyPreset);
    notifyListeners();
  }

  Future<void> setDisplayType(DisplayType type) async {
    _displayType = type;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyDisplayType, type.index);
    notifyListeners();
  }

  Map<String, dynamic> getBackgroundConfig() {
    return {
      'imagePath': imagePath,
      'displayType': _displayType.name,
      'preset': _preset?.toPayload(),
    };
  }
}
