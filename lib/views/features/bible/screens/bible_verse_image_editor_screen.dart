import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../services/image_compression_service.dart';
import '../utils/selection_decoration.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/color_picker_sheet.dart';

class BibleVerseImageEditorScreen extends StatefulWidget {
  final String bookName;
  final int chapter;
  final int verseNumber;
  final String verseText;

  const BibleVerseImageEditorScreen({
    super.key,
    required this.bookName,
    required this.chapter,
    required this.verseNumber,
    required this.verseText,
  });

  @override
  State<BibleVerseImageEditorScreen> createState() =>
      _BibleVerseImageEditorScreenState();
}

enum _EditableLayer { verse, reference }

/// Text styling of one layer of the image (the verse or its reference).
class _LayerStyle {
  _LayerStyle({
    required this.color,
    required this.fontSize,
    required this.wordSpacing,
  });

  Color color;
  double fontSize;
  double wordSpacing;
  TextAlign align = TextAlign.center;
  bool bold = true;
  bool italic = false;

  TextStyle toTextStyle({double? height}) => TextStyle(
    color: color,
    fontSize: fontSize,
    height: height,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    wordSpacing: wordSpacing,
  );
}

class _BibleVerseImageEditorScreenState
    extends State<BibleVerseImageEditorScreen> {
  final GlobalKey _canvasKey = GlobalKey();
  final TextEditingController _verseController = TextEditingController();

  late String _editedVerseText;
  _EditableLayer _selectedLayer = _EditableLayer.verse;

  int _selectedTemplateIndex = 0;
  Color _customBackgroundColor = const Color(0xFF0F172A);
  File? _backgroundImageFile;

  /// The image is laid out at this fixed size and scaled to fit the screen,
  /// so text wraps — and the shared image looks — the same on every device.
  static const Size _canvasSize = Size(300, 400);

  final _LayerStyle _verseStyle = _LayerStyle(
    color: Colors.white,
    fontSize: 14,
    wordSpacing: 1.2,
  );
  final _LayerStyle _referenceStyle = _LayerStyle(
    color: const Color(0xFFF8FAFC),
    fontSize: 12,
    wordSpacing: 1.0,
  );
  double _verseLineHeight = 1.35;
  Alignment _verseAlignment = const Alignment(0, 0.12);

  bool _isSharing = false;

  static const List<_BackgroundTemplate> _templates = [
    _BackgroundTemplate(colors: [Color(0xFFFFC857), Color(0xFFE9724C)]),
    _BackgroundTemplate(colors: [Color(0xFF0F4C75), Color(0xFF3282B8)]),
    _BackgroundTemplate(colors: [Color(0xFF1B4332), Color(0xFF2D6A4F)]),
    _BackgroundTemplate(colors: [Color(0xFF7F1D1D), Color(0xFFBE123C)]),
    _BackgroundTemplate(colors: [Color(0xFF111827), Color(0xFF312E81)]),
    _BackgroundTemplate(colors: [Color(0xFFE9C46A), Color(0xFFF4A261)]),
  ];

  static const List<Color> _textColorPresets = [
    Colors.white,
    Color(0xFFF8FAFC),
    Color(0xFFFACC15),
    Color(0xFFBFDBFE),
    Color(0xFFFBCFE8),
    Color(0xFFBBF7D0),
    Color(0xFFFFEDD5),
    Color(0xFF111827),
  ];

  String get _referenceText =>
      '${widget.bookName} ${widget.chapter}:${widget.verseNumber}';

  @override
  void initState() {
    super.initState();
    _editedVerseText = widget.verseText;
    _verseController.text = widget.verseText;
  }

  @override
  void dispose() {
    _verseController.dispose();
    super.dispose();
  }

  bool get _isEditingVerse => _selectedLayer == _EditableLayer.verse;

  /// Style of the layer the controls are currently editing.
  _LayerStyle get _activeStyle =>
      _isEditingVerse ? _verseStyle : _referenceStyle;

  void _updateActiveStyle(void Function(_LayerStyle style) change) =>
      setState(() => change(_activeStyle));

  Future<void> _pickBackgroundImage() async {
    // Downscaled before compositing — the editor renders this to an exported
    // image, so a full-resolution source only costs memory and time.
    final image = await ImageCompressionService().pickFromGallery();
    if (image == null || !mounted) return;

    setState(() {
      _backgroundImageFile = image;
    });
  }

  Future<void> _pickColor({
    required Color initialColor,
    required String title,
    required ValueChanged<Color> onSelected,
  }) async {
    final color = await showColorPickerSheet(
      context,
      title: title,
      initialColor: initialColor,
    );
    if (color != null && mounted) onSelected(color);
  }

  Future<void> _shareCanvasAsImage() async {
    if (_isSharing) return;

    setState(() {
      _isSharing = true;
    });

    try {
      await WidgetsBinding.instance.endOfFrame;

      final renderObject =
          _canvasKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (renderObject == null) {
        throw StateError('Preview is not ready');
      }

      final image = await renderObject.toImage(pixelRatio: 3);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Failed to encode image');
      }

      final pngBytes = byteData.buffer.asUint8List();
      final directory = await getTemporaryDirectory();
      final file = File(
        '${directory.path}/bible_verse_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(pngBytes);

      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: _referenceText),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to share image: $error')));
    } finally {
      if (mounted) {
        setState(() {
          _isSharing = false;
        });
      }
    }
  }

  void _resetVersePosition() {
    setState(() {
      _verseAlignment = const Alignment(0, 0.12);
    });
  }

  BoxDecoration _buildCanvasDecoration() {
    if (_backgroundImageFile != null) {
      return BoxDecoration(
        image: DecorationImage(
          image: FileImage(_backgroundImageFile!),
          fit: BoxFit.cover,
        ),
      );
    }

    if (_selectedTemplateIndex < 0) {
      return BoxDecoration(color: _customBackgroundColor);
    }

    final template = _templates[_selectedTemplateIndex];
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [template.colors.first, template.colors.last],
      ),
    );
  }

  Widget _buildCanvasPreview() {
    return RepaintBoundary(
      key: _canvasKey,
      child: SizedBox.fromSize(
        size: _canvasSize,
        child: MediaQuery.withNoTextScaling(
          child: Container(
            decoration: _buildCanvasDecoration(),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_backgroundImageFile != null)
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.16),
                          Colors.black.withValues(alpha: 0.36),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 14, 10, 14),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final verseWidth = constraints.maxWidth;

                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Align(
                            alignment: Alignment.topCenter,
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedLayer = _EditableLayer.reference;
                                });
                              },
                              child: _SelectionFrame(
                                child: Text(
                                  _referenceText,
                                  textAlign: _referenceStyle.align,
                                  style: _referenceStyle.toTextStyle(),
                                ),
                              ),
                            ),
                          ),
                          Align(
                            alignment: _verseAlignment,
                            child: GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedLayer = _EditableLayer.verse;
                                });
                              },
                              onPanUpdate: (details) {
                                setState(() {
                                  _selectedLayer = _EditableLayer.verse;
                                  _verseAlignment = Alignment(
                                    (_verseAlignment.x + details.delta.dx / 140)
                                        .clamp(-0.92, 0.92),
                                    (_verseAlignment.y + details.delta.dy / 180)
                                        .clamp(-0.9, 0.9),
                                  );
                                });
                              },
                              child: SizedBox(
                                width: verseWidth,
                                child: _buildVerseLayer(),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVerseLayer() {
    return _SelectionFrame(
      expandToMaxWidth: true,
      child: Text(
        _editedVerseText,
        textAlign: _verseStyle.align,
        style: _verseStyle.toTextStyle(height: _verseLineHeight),
      ),
    );
  }

  Widget _buildBackgroundTemplates() {
    return _buildHorizontalOptions(
      List.generate(_templates.length, (index) {
        final template = _templates[index];
        final isSelected =
            _backgroundImageFile == null && index == _selectedTemplateIndex;
        return GestureDetector(
          onTap: () {
            setState(() {
              _selectedTemplateIndex = index;
              _backgroundImageFile = null;
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [template.colors.first, template.colors.last],
              ),
              border: selectionBorder(
                context,
                isSelected: isSelected,
                selectedWidth: 3,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: 0.25),
                        blurRadius: 8,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
          ),
        );
      }),
    );
  }

  Widget _buildTextColorOptions() {
    return _buildHorizontalOptions([
      ..._textColorPresets.map((color) {
        final isSelected = _activeStyle.color.toARGB32() == color.toARGB32();
        return GestureDetector(
          onTap: () => _updateActiveStyle((s) => s.color = color),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: selectionBorder(
                context,
                isSelected: isSelected,
                selectedWidth: 3,
              ),
            ),
            child: color.computeLuminance() > 0.75
                ? AppIcon(
                    HugeIcons.strokeRoundedTick02,
                    size: 18,
                    color: isSelected ? Colors.black : Colors.transparent,
                  )
                : null,
          ),
        );
      }),
      FilledButton.tonalIcon(
        onPressed: () => _pickColor(
          initialColor: _activeStyle.color,
          title: _isEditingVerse ? 'Pick Verse Color' : 'Pick Reference Color',
          onSelected: (color) => _updateActiveStyle((s) => s.color = color),
        ),
        icon: AppIcon(HugeIcons.strokeRoundedColors),
        label: const Text('Custom'),
      ),
    ]);
  }

  /// Wraps onto extra lines instead of scrolling sideways, so options at the
  /// end of a row (e.g. "Justify") are never hidden off-screen.
  Widget _buildHorizontalOptions(List<Widget> children) {
    return Wrap(spacing: 10, runSpacing: 8, children: children);
  }

  Widget _buildLayerSelector() {
    return _buildHorizontalOptions([
      ChoiceChip(
        label: const Text('Verse'),
        avatar: AppIcon(HugeIcons.strokeRoundedText, size: 18),
        showCheckmark: false,
        selected: _selectedLayer == _EditableLayer.verse,
        onSelected: (_) {
          setState(() {
            _selectedLayer = _EditableLayer.verse;
          });
        },
      ),
      ChoiceChip(
        label: const Text('Reference'),
        avatar: AppIcon(HugeIcons.strokeRoundedBook02, size: 18),
        showCheckmark: false,
        selected: _selectedLayer == _EditableLayer.reference,
        onSelected: (_) {
          setState(() {
            _selectedLayer = _EditableLayer.reference;
          });
        },
      ),
    ]);
  }

  Widget _buildAlignmentSelector() {
    Widget chip({
      required TextAlign value,
      required HugeIconData icon,
      required String label,
    }) {
      return ChoiceChip(
        label: Text(label),
        avatar: AppIcon(icon, size: 18),
        // The avatar already identifies the option; a checkmark would be
        // drawn on top of it.
        showCheckmark: false,
        selected: _activeStyle.align == value,
        onSelected: (_) => _updateActiveStyle((s) => s.align = value),
      );
    }

    return _buildHorizontalOptions([
      chip(
        value: TextAlign.left,
        icon: HugeIcons.strokeRoundedTextAlignLeft,
        label: 'Left',
      ),
      chip(
        value: TextAlign.center,
        icon: HugeIcons.strokeRoundedTextAlignCenter,
        label: 'Center',
      ),
      chip(
        value: TextAlign.right,
        icon: HugeIcons.strokeRoundedTextAlignRight,
        label: 'Right',
      ),
      chip(
        value: TextAlign.justify,
        icon: HugeIcons.strokeRoundedTextAlignJustifyCenter,
        label: 'Justify',
      ),
    ]);
  }

  /// [compact] drops the tab icons to leave more height for the controls.
  Widget _buildControls({required bool compact}) {
    final colorScheme = Theme.of(context).colorScheme;
    Tab tab(String label, HugeIconData icon) => Tab(
      icon: compact ? null : AppIcon(icon),
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
    );

    return DefaultTabController(
      length: 3,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: colorScheme.surfaceContainerHighest,
              child: TabBar(
                labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                tabs: [
                  tab('Background', HugeIcons.strokeRoundedImage02),
                  tab('Text', HugeIcons.strokeRoundedTextFont),
                  tab('Content', HugeIcons.strokeRoundedNote02),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildBackgroundTemplates(),
                      const SizedBox(height: 14),
                      _buildHorizontalOptions([
                        FilledButton.tonalIcon(
                          onPressed: () => _pickColor(
                            initialColor: _customBackgroundColor,
                            title: 'Pick Background Color',
                            onSelected: (color) {
                              setState(() {
                                _customBackgroundColor = color;
                                _backgroundImageFile = null;
                                _selectedTemplateIndex = -1;
                              });
                            },
                          ),
                          icon: AppIcon(HugeIcons.strokeRoundedPaintBucket),
                          label: const Text('Color'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: _pickBackgroundImage,
                          icon: AppIcon(HugeIcons.strokeRoundedImage02),
                          label: const Text('Image'),
                        ),
                        if (_backgroundImageFile != null)
                          FilledButton.tonalIcon(
                            onPressed: () {
                              setState(() {
                                _backgroundImageFile = null;
                                if (_selectedTemplateIndex < 0) {
                                  _selectedTemplateIndex = 0;
                                }
                              });
                            },
                            icon: AppIcon(HugeIcons.strokeRoundedCancel01),
                            label: const Text('Remove'),
                          ),
                      ]),
                      if (_selectedTemplateIndex < 0) ...[
                        const SizedBox(height: 14),
                        Container(
                          height: 42,
                          decoration: BoxDecoration(
                            color: _customBackgroundColor,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: colorScheme.outlineVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildLayerSelector(),
                      const SizedBox(height: 14),
                      Text(
                        'Alignment',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      _buildAlignmentSelector(),
                      const SizedBox(height: 14),
                      Text(
                        'Text Color',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      _buildTextColorOptions(),
                      const SizedBox(height: 10),
                      Text(
                        'Size: ${_activeStyle.fontSize.toStringAsFixed(0)}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Slider(
                        value: _activeStyle.fontSize,
                        min: _isEditingVerse ? 6 : 4,
                        max: _isEditingVerse ? 64 : 34,
                        divisions: _isEditingVerse ? 46 : 22,
                        label: _activeStyle.fontSize.toStringAsFixed(0),
                        onChanged: (v) =>
                            _updateActiveStyle((s) => s.fontSize = v),
                      ),
                      Text(
                        'Word Spacing: ${_activeStyle.wordSpacing.toStringAsFixed(1)}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Slider(
                        value: _activeStyle.wordSpacing,
                        min: 0,
                        max: 8,
                        divisions: 32,
                        label: _activeStyle.wordSpacing.toStringAsFixed(1),
                        onChanged: (v) =>
                            _updateActiveStyle((s) => s.wordSpacing = v),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Style',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      _buildHorizontalOptions([
                        for (final (label, bold, italic) in const [
                          ('Normal', false, false),
                          ('Bold', true, false),
                          ('Italic', false, true),
                          ('Bold Italic', true, true),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected:
                                _activeStyle.bold == bold &&
                                _activeStyle.italic == italic,
                            onSelected: (_) => _updateActiveStyle(
                              (s) => s
                                ..bold = bold
                                ..italic = italic,
                            ),
                          ),
                      ]),
                      if (_isEditingVerse) ...[
                        Text(
                          'Line Spacing: ${_verseLineHeight.toStringAsFixed(2)}',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Slider(
                          value: _verseLineHeight,
                          min: 0.9,
                          max: 2.2,
                          divisions: 26,
                          label: _verseLineHeight.toStringAsFixed(2),
                          onChanged: (value) {
                            setState(() {
                              _verseLineHeight = value;
                            });
                          },
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _resetVersePosition,
                            icon: AppIcon(HugeIcons.strokeRoundedCenterFocus),
                            label: const Text('Reset Position'),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _verseController,
                            expands: true,
                            maxLines: null,
                            minLines: null,
                            textAlignVertical: TextAlignVertical.top,
                            decoration: const InputDecoration(
                              hintText: 'Edit verse text',
                              alignLabelWithHint: true,
                            ),
                            onChanged: (value) {
                              setState(() {
                                _editedVerseText = value;
                                _selectedLayer = _EditableLayer.verse;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditorLayout(BoxConstraints constraints) {
    const gap = 16.0;
    const minControlsHeight = 170.0;
    // From the screen, not [constraints]: those shrink when the keyboard
    // opens, and flipping the layout mid-typing would move the text field.
    final sideBySide =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    // With the keyboard open there may be no room for both halves. Scroll
    // then, rather than squeezing the controls to nothing.
    final height = math.max(constraints.maxHeight, sideBySide ? 200.0 : 360.0);
    final previewWidth = math.min(
      height * _canvasSize.aspectRatio,
      constraints.maxWidth * 0.5,
    );
    final previewHeight = math.min(
      height * 0.55,
      height - gap - minControlsHeight,
    );

    return SingleChildScrollView(
      child: SizedBox(
        height: height,
        child: Flex(
          direction: sideBySide ? Axis.horizontal : Axis.vertical,
          children: [
            SizedBox(
              width: sideBySide ? previewWidth : null,
              height: sideBySide ? null : previewHeight,
              child: Center(
                child: FittedBox(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: _buildCanvasPreview(),
                  ),
                ),
              ),
            ),
            const SizedBox.square(dimension: gap),
            Expanded(child: _buildControls(compact: height < 480)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Verse Editor'),
        actions: [
          IconButton(
            onPressed: _isSharing ? null : _shareCanvasAsImage,
            icon: _isSharing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : AppIcon(HugeIcons.strokeRoundedShare08),
            tooltip: 'Share as Image',
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return _buildEditorLayout(constraints);
            },
          ),
        ),
      ),
    );
  }
}

class _SelectionFrame extends StatelessWidget {
  final Widget child;
  final bool expandToMaxWidth;

  const _SelectionFrame({required this.child, this.expandToMaxWidth = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: expandToMaxWidth ? double.infinity : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: child,
      ),
    );
  }
}

class _BackgroundTemplate {
  final List<Color> colors;

  const _BackgroundTemplate({required this.colors});
}
