import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/utils/localization_helper.dart';
import 'photo_markup.dart';

typedef PhotoDraftResult = ({List<String> paths, String caption});

class PhotoDraftScreen extends StatefulWidget {
  const PhotoDraftScreen({super.key, required this.paths});

  final List<String> paths;

  @override
  State<PhotoDraftScreen> createState() => _PhotoDraftScreenState();
}

class _PhotoDraftScreenState extends State<PhotoDraftScreen> {
  static const _colors = [
    Color(0xFFFFFFFF),
    Color(0xFF18181B),
    Color(0xFFF12845),
    Color(0xFFFFD22E),
    Color(0xFF31DB7D),
    Color(0xFF45A8FF),
  ];
  static const _widths = [0.008, 0.016, 0.03];
  static const _initialTextBounds = Rect.fromLTWH(0.16, 0.27, 0.68, 0.38);

  final _applied = <int, List<PhotoMark>>{};
  final _text = TextEditingController();
  final _caption = TextEditingController();
  bool _dataSaver = false;
  final _textFocus = FocusNode();
  final _invalidPhotos = <int>{};
  ui.Image? _image;
  int _index = 0;
  late List<PhotoMark> _draft;
  List<Offset> _points = const [];
  bool _editing = false;
  bool _saving = false;
  bool _saveError = false;
  PhotoTool _tool = PhotoTool.pen;
  Color _color = _colors[2];
  double _width = _widths[1];
  Rect? _textBounds;

  @override
  void initState() {
    super.initState();
    unawaited(_show(0));
  }

  @override
  void dispose() {
    _text.dispose();
    _caption.dispose();
    _textFocus.dispose();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _show(int index) async {
    final previous = _image;
    setState(() {
      _index = index;
      _image = null;
      _saveError = false;
    });
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    try {
      final image = await loadDraftImage(widget.paths[index]);
      if (!mounted || _index != index || _image != null) {
        image.dispose();
        return;
      }
      setState(() {
        _image = image;
        _invalidPhotos.remove(index);
      });
    } catch (_) {
      if (!mounted || _index != index) return;
      setState(() => _invalidPhotos.add(index));
    }
  }

  void _beginEdit() {
    FocusScope.of(context).unfocus();
    setState(() {
      _editing = true;
      _draft = [...?_applied[_index]];
      _tool = PhotoTool.pen;
      _saveError = false;
    });
  }

  void _endEdit({required bool apply}) {
    _textFocus.unfocus();
    setState(() {
      if (apply) _applied[_index] = List.unmodifiable(_draft);
      _editing = false;
      _points = const [];
      _textBounds = null;
      _text.clear();
    });
  }

  void _chooseTool(PhotoTool tool) {
    _textFocus.unfocus();
    setState(() {
      _tool = tool;
      if (tool == PhotoTool.text) {
        _textBounds = _initialTextBounds;
      } else {
        _textBounds = null;
        _text.clear();
      }
    });
  }

  PhotoText _textMark(Rect bounds) => PhotoText(
    text: _text.text.trim(),
    color: _color,
    bounds: bounds,
    direction: Directionality.of(context),
  );

  void _placeText() {
    final bounds = _textBounds;
    if (bounds == null || _text.text.trim().isEmpty) return;
    setState(() {
      _draft = [..._draft, _textMark(bounds)];
      _textBounds = null;
      _tool = PhotoTool.pen;
      _text.clear();
    });
    _textFocus.unfocus();
  }

  void _moveText(Offset delta, Size size) {
    final bounds = _textBounds!;
    final dx = (bounds.left + delta.dx / size.width).clamp(
      0.0,
      1 - bounds.width,
    );
    final dy = (bounds.top + delta.dy / size.height).clamp(
      0.0,
      1 - bounds.height,
    );
    setState(
      () => _textBounds = Rect.fromLTWH(dx, dy, bounds.width, bounds.height),
    );
  }

  void _resizeText(Offset delta, Size size) {
    final bounds = _textBounds!;
    final width = (bounds.width + delta.dx / size.width).clamp(
      0.24,
      1 - bounds.left,
    );
    final height = (bounds.height + delta.dy / size.height).clamp(
      0.20,
      1 - bounds.top,
    );
    setState(
      () => _textBounds = Rect.fromLTWH(bounds.left, bounds.top, width, height),
    );
  }

  Future<void> _send() async {
    if (_saving || _editing || _image == null) return;
    setState(() {
      _saving = true;
      _saveError = false;
    });
    Directory? outputFolder;
    try {
      final paths = widget.paths.toList();
      for (var i = 0; i < paths.length; i++) {
        final marks = _applied[i] ?? const <PhotoMark>[];
        if (marks.isEmpty && !_dataSaver) continue;
        outputFolder ??= await (await getTemporaryDirectory()).createTemp(
          'chat-edited-',
        );
        paths[i] = await saveMarkedPhoto(
          paths[i],
          marks,
          outputFolder,
          i,
          dataSaver: _dataSaver,
        );
      }
      if (mounted) {
        setState(() => _saving = false);
        context.pop<PhotoDraftResult>((
          paths: paths,
          caption: _caption.text.trim(),
        ));
        return;
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = true;
        });
      }
    }
    if (outputFolder != null) {
      try {
        await outputFolder.delete(recursive: true);
      } on FileSystemException {
        // The OS can reclaim the temporary directory.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final image = _image;
    return PopScope(
      canPop: !_saving && !_editing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _editing) _endEdit(apply: false);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: l10n.cancel,
            onPressed: _saving
                ? null
                : _editing
                ? () => _endEdit(apply: false)
                : () => context.pop(),
            icon: const Icon(Icons.close),
          ),
          title: Text(_editing ? l10n.chatPhotoEdit : l10n.chatPhotoPreview),
          actions: [
            if (!_editing)
              PopupMenuButton<bool>(
                tooltip: l10n.composeToolsPhotoQuality,
                enabled: !_saving,
                initialValue: _dataSaver,
                icon: Icon(
                  _dataSaver ? Icons.data_saver_on : Icons.hd_outlined,
                ),
                onSelected: (choice) => setState(() => _dataSaver = choice),
                itemBuilder: (_) => [
                  for (final (value, label, hint) in [
                    (
                      false,
                      l10n.composeToolsOriginal,
                      l10n.composeToolsOriginalDescription,
                    ),
                    (
                      true,
                      l10n.composeToolsStandard,
                      l10n.composeToolsStandardDescription,
                    ),
                  ])
                    PopupMenuItem(
                      value: value,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 32,
                            child: _dataSaver == value
                                ? const Icon(Icons.check, size: 20)
                                : null,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(label),
                                Text(hint, style: theme.textTheme.bodySmall),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            if (_editing)
              IconButton(
                tooltip: l10n.chatPhotoApply,
                onPressed: _textBounds == null
                    ? () => _endEdit(apply: true)
                    : null,
                icon: const Icon(Icons.check),
              )
            else
              IconButton(
                tooltip: l10n.chatPhotoEdit,
                onPressed: image != null && !_saving ? _beginEdit : null,
                icon: const Icon(Icons.edit_outlined),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              if (_saving) const LinearProgressIndicator(),
              Expanded(
                child: ColoredBox(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: image != null
                        ? _canvas(image)
                        : Center(
                            child: _invalidPhotos.contains(_index)
                                ? Text(l10n.chatPhotoOpenFailed)
                                : const CircularProgressIndicator(),
                          ),
                  ),
                ),
              ),
              if (_editing)
                _toolbar(l10n)
              else ...[
                if (widget.paths.length > 1) _thumbnails(l10n),
                if (_saveError)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      l10n.chatPhotoSaveFailed,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _caption,
                          enabled: !_saving,
                          minLines: 1,
                          maxLines: 3,
                          onTapOutside: (_) => FocusScope.of(context).unfocus(),
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            hintText: l10n.composeToolsCaption,
                            hintStyle: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed:
                            _saving ||
                                image == null ||
                                _invalidPhotos.isNotEmpty
                            ? null
                            : _send,
                        icon: const Icon(Icons.send_outlined),
                        label: Text(l10n.chatPhotoSend),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _canvas(ui.Image image) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final imageSize = Size(image.width.toDouble(), image.height.toDouble());
        final size = applyBoxFit(
          BoxFit.contain,
          imageSize,
          constraints.biggest,
        ).destination;
        final drawing = _editing && _textBounds == null;
        final draftStroke = _points.isNotEmpty ? _stroke() : null;
        final marks = _editing
            ? [..._draft, ?draftStroke]
            : (_applied[_index] ?? const <PhotoMark>[]);

        return Center(
          child: SizedBox.fromSize(
            size: size,
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                RawImage(image: image, fit: BoxFit.fill),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: drawing && _tool == PhotoTool.pen
                      ? (details) {
                          _startStroke(details.localPosition, size);
                          _finishStroke();
                        }
                      : null,
                  onPanStart: drawing
                      ? (details) => _startStroke(details.localPosition, size)
                      : null,
                  onPanUpdate: drawing
                      ? (details) => _updateStroke(details.localPosition, size)
                      : null,
                  onPanEnd: drawing ? (_) => _finishStroke() : null,
                  onPanCancel: drawing
                      ? () => setState(() => _points = const [])
                      : null,
                  child: CustomPaint(painter: PhotoMarkupPainter(marks)),
                ),
                if (_textBounds case final bounds?) _editableText(bounds, size),
              ],
            ),
          ),
        );
      },
    );
  }

  Offset _normalize(Offset position, Size size) => Offset(
    (position.dx / size.width).clamp(0.0, 1.0),
    (position.dy / size.height).clamp(0.0, 1.0),
  );

  PhotoStroke _stroke() =>
      PhotoStroke(tool: _tool, color: _color, width: _width, points: _points);

  void _startStroke(Offset position, Size size) {
    setState(() => _points = [_normalize(position, size)]);
  }

  void _updateStroke(Offset position, Size size) {
    final point = _normalize(position, size);
    setState(() {
      _points = _tool == PhotoTool.pen
          ? [..._points, point]
          : [_points.first, point];
    });
  }

  void _finishStroke() {
    if (_points.isEmpty) return;
    setState(() {
      _draft = [..._draft, _stroke()];
      _points = const [];
    });
  }

  Widget _editableText(Rect bounds, Size imageSize) {
    final l10n = LocalizationHelper.of(context);
    final mark = _textMark(bounds);
    final rect = mark.layoutOn(imageSize);
    final theme = Theme.of(context);
    final style = mark.styleFor(imageSize);
    final accent = theme.colorScheme.primary;
    return Positioned.fromRect(
      rect: rect,
      child: TextFieldTapRegion(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: accent, width: 2),
                ),
                child: TextField(
                  controller: _text,
                  focusNode: _textFocus,
                  maxLines: null,
                  expands: true,
                  keyboardType: TextInputType.multiline,
                  style: style.copyWith(
                    fontSize: style.fontSize!.clamp(12, double.infinity),
                  ),
                  cursorColor: _color,
                  onChanged: (_) => setState(() {}),
                  onTapOutside: (_) => _textFocus.unfocus(),
                  decoration: InputDecoration(
                    hintText: l10n.chatPhotoTextHint,
                    hintStyle: style.copyWith(
                      fontSize: style.fontSize!.clamp(10, 14),
                      color: Colors.grey.shade300,
                      shadows: const [
                        Shadow(color: Colors.black, blurRadius: 4),
                      ],
                    ),
                    border: InputBorder.none,
                    isCollapsed: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ),
            Positioned(
              top: -12,
              right: -12,
              child: _textHandle(
                icon: Icons.open_with,
                label: l10n.chatPhotoMoveText,
                onMove: (delta) => _moveText(delta, imageSize),
              ),
            ),
            Positioned(
              right: -12,
              bottom: -12,
              child: _textHandle(
                icon: Icons.open_in_full,
                label: l10n.chatPhotoResizeText,
                onMove: (delta) => _resizeText(delta, imageSize),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _textHandle({
    required IconData icon,
    required String label,
    required ValueChanged<Offset> onMove,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (details) => onMove(details.delta),
        child: SizedBox.square(
          dimension: 42,
          child: Center(
            child: CircleAvatar(
              radius: 13,
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              child: Icon(icon, size: 15),
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolbar(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final tools = [
      (PhotoTool.pen, Icons.gesture, l10n.chatPhotoPen),
      (PhotoTool.line, Icons.horizontal_rule, l10n.chatPhotoLine),
      (PhotoTool.rectangle, Icons.crop_square, l10n.chatPhotoRectangle),
      (PhotoTool.oval, Icons.circle_outlined, l10n.chatPhotoOval),
      (PhotoTool.text, Icons.title, l10n.chatPhotoText),
    ];
    final colorNames = [
      l10n.chatPhotoWhite,
      l10n.chatPhotoBlack,
      l10n.chatPhotoRed,
      l10n.chatPhotoYellow,
      l10n.chatPhotoGreen,
      l10n.chatPhotoBlue,
    ];
    final widths = [
      l10n.chatPhotoThinStroke,
      l10n.chatPhotoMediumStroke,
      l10n.chatPhotoThickStroke,
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.34,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Column(
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final (tool, icon, label) in tools)
                  IconButton(
                    tooltip: label,
                    isSelected: _tool == tool,
                    style: IconButton.styleFrom(
                      foregroundColor: _tool == tool
                          ? theme.colorScheme.onPrimaryContainer
                          : null,
                      backgroundColor: _tool == tool
                          ? theme.colorScheme.primaryContainer
                          : null,
                    ),
                    icon: Icon(icon),
                    onPressed: () => _chooseTool(tool),
                  ),
                IconButton(
                  tooltip: l10n.chatPhotoUndo,
                  onPressed: _draft.isEmpty || _textBounds != null
                      ? null
                      : () => setState(
                          () => _draft = _draft.sublist(0, _draft.length - 1),
                        ),
                  icon: const Icon(Icons.undo),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final (index, color) in _colors.indexed)
                  IconButton(
                    tooltip: colorNames[index],
                    isSelected: _color == color,
                    onPressed: () => setState(() => _color = color),
                    icon: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(color: theme.colorScheme.outline),
                      ),
                      child: _color == color
                          ? Icon(
                              Icons.check,
                              size: 16,
                              color: color.computeLuminance() > 0.5
                                  ? Colors.black
                                  : Colors.white,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
            if (_textBounds != null)
              FilledButton.tonal(
                onPressed: _text.text.trim().isEmpty ? null : _placeText,
                child: Text(l10n.chatPhotoPlaceText),
              )
            else
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (final (index, width) in _widths.indexed)
                    IconButton(
                      tooltip: widths[index],
                      isSelected: _width == width,
                      style: IconButton.styleFrom(
                        backgroundColor: _width == width
                            ? theme.colorScheme.primaryContainer
                            : null,
                      ),
                      onPressed: () => setState(() => _width = width),
                      icon: Icon(Icons.circle, size: 8.0 + index * 5),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _thumbnails(AppLocalizations l10n) {
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: 70,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        itemCount: widget.paths.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) => Semantics(
          selected: index == _index,
          button: true,
          child: Tooltip(
            message: l10n.chatPhotoSelect(index + 1, widget.paths.length),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _saving || index == _index
                  ? null
                  : () => unawaited(_show(index)),
              child: Container(
                width: 62,
                foregroundDecoration: BoxDecoration(
                  border: Border.all(
                    color: index == _index ? color : Colors.transparent,
                    width: 3,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(
                    File(widget.paths[index]),
                    fit: BoxFit.cover,
                    cacheWidth: 144,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
