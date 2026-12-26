import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';

import '../../../../models/celebration.dart';
import '../../../../services/celebration_service.dart';
import '../../../../services/image_compression_service.dart';
import '../../../../services/server_service.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/background_preset_picker.dart';
import '../../../widgets/color_picker_sheet.dart';
import '../../../widgets/confirm_sheet.dart';
import '../../../widgets/name_sheet.dart';
import '../utils/present_celebration.dart';
import '../widgets/celebration_slide_view.dart';
import '../widgets/live_bar.dart';

/// Edits one celebration slide. Displays keep showing what was last presented
/// until the user taps Present or Update.
class CelebrationEditorScreen extends StatefulWidget {
  final ServerService serverService;
  final CelebrationOccasion occasion;

  const CelebrationEditorScreen({
    super.key,
    required this.serverService,
    required this.occasion,
  });

  @override
  State<CelebrationEditorScreen> createState() =>
      _CelebrationEditorScreenState();
}

class _CelebrationEditorScreenState extends State<CelebrationEditorScreen> {
  static const List<Color> _textColors = [
    Colors.white,
    Color(0xFFFACC15),
    Color(0xFFBFDBFE),
    Color(0xFFFBCFE8),
    Color(0xFFBBF7D0),
    Color(0xFF111827),
  ];

  final TextEditingController _heading = TextEditingController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _message = TextEditingController();
  final BurstController _burst = BurstController();

  late final CelebrationService _service = context.read<CelebrationService>();

  /// What is being edited. Saving moves on to the saved copy.
  late CelebrationOccasion _occasion = widget.occasion;
  CelebrationSlide get _slide => _service.slideFor(_occasion);
  String get _label => _service.labelFor(_occasion);

  @override
  void initState() {
    super.initState();
    _fillFields();
  }

  @override
  void dispose() {
    _heading.dispose();
    _name.dispose();
    _message.dispose();
    _burst.dispose();
    super.dispose();
  }

  void _fillFields() {
    final text = _slide.textIn(_service.language);
    _heading.text = text.heading;
    _name.text = text.name;
    _message.text = text.message;
  }

  void _onTextChanged() => _service.updateText(
    _occasion,
    SlideText(heading: _heading.text, name: _name.text, message: _message.text),
  );

  void _update(CelebrationSlide slide) => _service.update(_occasion, slide);

  void _fire(SlideEffect effect) {
    _service.fire(effect);
    _burst.fire(effect);
  }

  Future<void> _reset() async {
    final confirmed = await confirmAction(
      context,
      title: 'Reset slide',
      message:
          'Your text, pictures and choices for ${_occasion.label} will be '
          'replaced with the original slide.',
      confirmLabel: 'Reset',
    );
    if (!confirmed || !mounted) return;
    await _service.reset(_occasion);
    if (mounted) _fillFields();
  }

  /// Saves a copy to My slides and carries on editing that, so whatever the
  /// user changes next is kept there too.
  Future<void> _saveAs() async {
    final messenger = ScaffoldMessenger.of(context);
    final person = _name.text.trim();
    final isCopy = _service.isSaved(_occasion);
    final name = await showNameSheet(
      context,
      title: isCopy ? 'Make a copy' : 'Save to My slides',
      label: 'Name',
      confirmLabel: 'Save',
      initialValue: isCopy
          ? '$_label copy'
          : person.isEmpty
          ? _label
          : '$person - $_label',
    );
    final label = name?.trim() ?? '';
    if (label.isEmpty || !mounted) return;
    setState(() => _occasion = _service.saveAs(_occasion, label));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('"$label" saved. Changes now save by themselves.'),
        ),
      );
  }

  Future<void> _rename() async {
    final name = await showNameSheet(
      context,
      title: 'Rename slide',
      label: 'Name',
      confirmLabel: 'Rename',
      initialValue: _label,
    );
    final label = name?.trim() ?? '';
    if (label.isNotEmpty) _service.rename(_occasion, label);
  }

  Future<void> _delete() async {
    final navigator = Navigator.of(context);
    final confirmed = await confirmAction(
      context,
      title: 'Delete slide',
      message: '"$_label" will be removed from My slides.',
    );
    if (!confirmed) return;
    navigator.pop();
    await _service.delete(_occasion);
  }

  Future<void> _pickImage({required bool asBackground}) async {
    final messenger = ScaffoldMessenger.of(context);
    final image = await ImageCompressionService().pickFromGallery();
    if (image == null) return;
    final saved = await _service.setImage(
      _occasion,
      image,
      asBackground: asBackground,
    );
    if (!saved) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Failed to save image')),
      );
    }
  }

  Future<void> _pickTextColor() async {
    final color = await showColorPickerSheet(
      context,
      title: 'Pick Text Color',
      initialColor: _slide.resolvedTextColor,
      enableAlpha: false,
    );
    if (color != null) _update(_slide.copyWith(textColor: () => color));
  }

  @override
  Widget build(BuildContext context) {
    context.watch<CelebrationService>();
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_label),
          actions: [
            // Saved slides keep every change by themselves.
            if (_service.isSaved(_occasion))
              PopupMenuButton<VoidCallback>(
                icon: AppIcon(HugeIcons.strokeRoundedMoreVertical),
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: _saveAs,
                    child: const Text('Make a copy'),
                  ),
                  PopupMenuItem(value: _rename, child: const Text('Rename')),
                  PopupMenuItem(value: _delete, child: const Text('Delete')),
                ],
              )
            else ...[
              TextButton(onPressed: _saveAs, child: const Text('Save')),
              const SizedBox(width: 8),
            ],
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final isWide =
                constraints.maxWidth >= 640 &&
                constraints.maxWidth > constraints.maxHeight;
            if (isWide) {
              return Row(
                children: [
                  Expanded(flex: 6, child: Center(child: _buildPreview())),
                  const VerticalDivider(width: 1),
                  Expanded(flex: 5, child: _buildControls()),
                ],
              );
            }
            return Column(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * 0.38,
                  ),
                  child: _buildPreview(),
                ),
                Expanded(child: _buildControls()),
              ],
            );
          },
        ),
        bottomNavigationBar: _buildLiveBar(),
      ),
    );
  }

  Widget _buildPreview() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: CelebrationSlideView(
          slide: _slide,
          language: _service.language,
          burstController: _burst,
        ),
      ),
    );
  }

  Widget _buildLiveBar() {
    final isOnScreen = _service.isOnScreen(_occasion);
    return LiveBar(
      onFire: widget.serverService.isRunning ? _fire : null,
      onStop: _service.isLive ? _service.stop : null,
      onPresent: () =>
          presentCelebration(context, widget.serverService, _occasion),
      presentLabel: !isOnScreen
          ? 'Present'
          : _service.hasUnsentChanges(_occasion)
          ? 'Update screen'
          : 'Play again',
    );
  }

  Widget _buildControls() {
    return Column(
      children: [
        TabBar(
          labelPadding: EdgeInsets.zero,
          tabs: [
            _buildTab(HugeIcons.strokeRoundedText, 'Text'),
            _buildTab(HugeIcons.strokeRoundedImage02, 'Image'),
            _buildTab(HugeIcons.strokeRoundedPaintBoard, 'Background'),
            _buildTab(HugeIcons.strokeRoundedParty, 'Animation'),
          ],
        ),
        Expanded(
          child: TabBarView(
            children: [
              _buildPanel(_buildTextControls()),
              _buildPanel(_buildImageControls()),
              _buildPanel(_buildBackgroundControls()),
              _buildPanel(_buildAnimationControls()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTab(HugeIconData icon, String label) => Tab(
    height: 54,
    icon: AppIcon(icon, size: 20),
    iconMargin: const EdgeInsets.only(bottom: 2),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(label, style: const TextStyle(fontSize: 12)),
    ),
  );

  Widget _buildPanel(List<Widget> children) =>
      ListView(padding: const EdgeInsets.all(16), children: children);

  List<Widget> _buildTextControls() => [
    TextField(
      controller: _heading,
      onChanged: (_) => _onTextChanged(),
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(labelText: 'Heading'),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _name,
      onChanged: (_) => _onTextChanged(),
      textInputAction: TextInputAction.next,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(labelText: _occasion.nameHint),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _message,
      onChanged: (_) => _onTextChanged(),
      minLines: 2,
      maxLines: 5,
      decoration: const InputDecoration(labelText: 'Message or verse'),
    ),
    const SizedBox(height: 16),
    _buildLabel('Text colour'),
    _buildColorOptions(),
    if (_service.isEdited(_occasion) && !_service.isSaved(_occasion)) ...[
      const SizedBox(height: 16),
      TextButton.icon(
        onPressed: _reset,
        icon: AppIcon(HugeIcons.strokeRoundedRefresh, size: 20),
        label: const Text('Reset this slide'),
      ),
    ],
  ];

  Widget _buildColorOptions() {
    final selected = _slide.textColor;
    final isCustom = selected != null && !_textColors.contains(selected);
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        _ColorDot(
          color: _slide.layout.ink,
          tooltip: 'Match the background',
          icon: HugeIcons.strokeRoundedMagicWand01,
          isSelected: selected == null,
          onTap: () => _update(_slide.copyWith(textColor: () => null)),
        ),
        for (final color in _textColors)
          _ColorDot(
            color: color,
            tooltip: 'Text colour',
            isSelected: selected == color,
            onTap: () => _update(_slide.copyWith(textColor: () => color)),
          ),
        _ColorDot(
          color: isCustom ? selected : Theme.of(context).colorScheme.surface,
          tooltip: 'Pick another colour',
          icon: HugeIcons.strokeRoundedColors,
          isSelected: isCustom,
          onTap: _pickTextColor,
        ),
      ],
    );
  }

  List<Widget> _buildImageControls() {
    final hasPhoto = _slide.photo != null;
    return [
      Text(
        'The photo sits beside the text, for example the birthday person or '
        'the couple.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 12),
      FilledButton.tonalIcon(
        onPressed: () => _pickImage(asBackground: false),
        icon: AppIcon(HugeIcons.strokeRoundedImageAdd01),
        label: Text(hasPhoto ? 'Change photo' : 'Add a photo'),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      ),
      if (hasPhoto) ...[
        const SizedBox(height: 16),
        _buildLabel('Shape'),
        _buildChoice(
          values: PhotoShape.values,
          selected: _slide.photoShape,
          label: (shape) => shape.label,
          onSelected: (shape) => _update(_slide.copyWith(photoShape: shape)),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => _update(_slide.copyWith(photo: () => null)),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          child: const Text('Remove photo'),
        ),
      ],
    ];
  }

  List<Widget> _buildBackgroundControls() => [
    BackgroundPresetPicker(
      selectedId: _slide.backgroundId,
      showPlain: true,
      onSelected: (preset) => _update(
        _slide.copyWith(backgroundId: preset.id, backgroundImage: () => null),
      ),
      imagePath: _slide.backgroundImage,
      isImageSelected: _slide.backgroundImage != null,
    ),
    const SizedBox(height: 16),
    FilledButton.tonalIcon(
      onPressed: () => _pickImage(asBackground: true),
      icon: AppIcon(HugeIcons.strokeRoundedImageAdd01),
      label: Text(
        _slide.backgroundImage == null
            ? 'Use your own photo'
            : 'Change your photo',
      ),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
    ),
  ];

  List<Widget> _buildAnimationControls() => [
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final effect in SlideEffect.values)
          ChoiceChip(
            avatar: AppIcon(effect.icon, size: 18),
            label: Text(effect.label),
            showCheckmark: false,
            selected: _slide.effect == effect,
            onSelected: (_) => _update(_slide.copyWith(effect: effect)),
          ),
      ],
    ),
    if (_slide.effect != SlideEffect.none) ...[
      const SizedBox(height: 16),
      _buildLabel('Amount'),
      Slider(
        value: _slide.amount.toDouble(),
        min: 10,
        max: 100,
        divisions: 18,
        onChanged: (value) => _update(_slide.copyWith(amount: value.round())),
      ),
    ],
    const SizedBox(height: 16),
    _buildLabel('How the text enters'),
    _buildChoice(
      values: TextEntrance.values,
      selected: _slide.entrance,
      label: (entrance) => entrance.label,
      onSelected: (entrance) => _update(_slide.copyWith(entrance: entrance)),
    ),
  ];

  Widget _buildLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _buildChoice<T extends Object>({
    required List<T> values,
    required T selected,
    required String Function(T value) label,
    required ValueChanged<T> onSelected,
  }) => SegmentedButton<T>(
    showSelectedIcon: false,
    segments: [
      for (final value in values)
        ButtonSegment(value: value, label: Text(label(value))),
    ],
    selected: {selected},
    onSelectionChanged: (selection) => onSelected(selection.first),
  );
}

/// A round colour swatch with a full-size tap target.
class _ColorDot extends StatelessWidget {
  final Color color;
  final String tooltip;
  final HugeIconData? icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _ColorDot({
    required this.color,
    required this.tooltip,
    this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final icon = this.icon;
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      isSelected: isSelected,
      padding: const EdgeInsets.all(5),
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      icon: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected ? colorScheme.primary : colorScheme.outline,
            width: isSelected ? 3 : 1,
          ),
        ),
        child: icon == null
            ? null
            : AppIcon(
                icon,
                size: 18,
                color: color.computeLuminance() > 0.4
                    ? Colors.black
                    : Colors.white,
              ),
      ),
    );
  }
}
