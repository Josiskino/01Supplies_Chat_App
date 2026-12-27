import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../config/theme/widgets/popup_menu_theme.dart';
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
  /// Quiet grey of the editor's own controls, which must not compete with
  /// the photo.
  static const _control = Color(0xFFA3A3A0);
  static const _field = Color(0xFF262624);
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
    // Leaving the text tool keeps what was typed rather than losing it.
    if (_textBounds != null && tool != PhotoTool.text) _placeText();
    _textFocus.unfocus();
    setState(() {
      _tool = tool;
      if (tool == PhotoTool.text) {
        _textBounds ??= _initialTextBounds;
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

  /// Drops the text being edited; a text placed earlier and reopened is
  /// removed from the photo.
  void _discardText() {
    _textFocus.unfocus();
    setState(() {
      _textBounds = null;
      _tool = PhotoTool.pen;
      _text.clear();
    });
  }

  /// Reopens the placed text under [position], if any, for editing, moving
  /// or deleting.
  bool _pickText(Offset position, Size size) {
    for (var i = _draft.length - 1; i >= 0; i--) {
      final mark = _draft[i];
      if (mark is! PhotoText ||
          !mark.layoutOn(size).inflate(8).contains(position)) {
        continue;
      }
      setState(() {
        _draft = [..._draft]..removeAt(i);
        _tool = PhotoTool.text;
        _color = mark.color;
        _textBounds = mark.bounds;
        _text.text = mark.text;
      });
      _textFocus.requestFocus();
      return true;
    }
    return false;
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

  /// The editor stays dark whatever the app theme, like a camera roll.
  ThemeData _editorTheme(BuildContext context) {
    // Built from the app theme rather than from the dark theme, to keep the
    // fonts already loaded and avoid rebuilding a full theme on each frame.
    final app = Theme.of(context);
    const icons = IconThemeData(color: _control);
    return ThemeData(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.dark(
        primary: app.colorScheme.primary,
        onPrimary: Colors.white,
        primaryContainer: const Color(0xFF352675),
        onPrimaryContainer: const Color(0xFFB3C7FF),
        surface: const Color(0xFF1C1C1B),
        error: app.colorScheme.error,
      ),
      textTheme: app.textTheme.apply(
        bodyColor: Colors.white,
        displayColor: Colors.white,
      ),
      popupMenuTheme: TPopupMenuTheme.dark,
      scaffoldBackgroundColor: Colors.black,
      iconTheme: icons,
      appBarTheme: const AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        foregroundColor: _control,
        iconTheme: icons,
        actionsIconTheme: icons,
        // The app paints its status bar in the light app bar colour; the
        // editor needs it black, with light icons.
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.black,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.black,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
      ),
    );
  }

  /// Lays [child] out in its place but paints it above the keyboard, so that
  /// the photo keeps its size while typing.
  Widget _aboveKeyboard(Widget child, {bool opaque = true}) {
    final media = MediaQuery.of(context);
    final lift = math.max(
      0.0,
      media.viewInsets.bottom - media.viewPadding.bottom,
    );
    return Transform.translate(
      offset: Offset(0, -lift),
      child: opaque ? ColoredBox(color: Colors.black, child: child) : child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _editorTheme(context),
      child: Builder(builder: _page),
    );
  }

  Widget _page(BuildContext context) {
    final l10n = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final image = _image;
    final canSend = !_saving && image != null && _invalidPhotos.isEmpty;
    return PopScope(
      canPop: !_saving && !_editing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _editing) _endEdit(apply: false);
      },
      child: Scaffold(
        // The keyboard covers the bottom of the photo instead of shrinking
        // it: the bars below are lifted above it by [_aboveKeyboard].
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          leading: IconButton(
            tooltip: l10n.cancel,
            onPressed: _saving
                ? null
                : _editing
                ? () => _endEdit(apply: false)
                : () => context.pop(),
            icon: const Icon(Icons.close_rounded),
          ),
          actions: [
            if (!_editing)
              PopupMenuButton<bool>(
                tooltip: l10n.composeToolsPhotoQuality,
                enabled: !_saving,
                initialValue: _dataSaver,
                icon: Icon(_dataSaver ? Icons.sd_outlined : Icons.hd_outlined),
                position: PopupMenuPosition.under,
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
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      height: 64,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(label),
                                const SizedBox(height: 2),
                                Text(
                                  hint,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: _control,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_dataSaver == value)
                            Padding(
                              padding: const EdgeInsets.only(left: 12),
                              child: Icon(
                                Icons.check_rounded,
                                size: 20,
                                color: theme.colorScheme.primary,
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
                onPressed: () {
                  _placeText();
                  _endEdit(apply: true);
                },
                icon: const Icon(Icons.check_rounded),
              )
            else
              IconButton(
                tooltip: l10n.chatPhotoEdit,
                onPressed: image != null && !_saving ? _beginEdit : null,
                icon: const Icon(Icons.edit_outlined),
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewPaddingOf(context).bottom,
          ),
          child: Column(
            children: [
              if (_saving) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: image != null
                      ? _canvas(image)
                      : Center(
                          child: _invalidPhotos.contains(_index)
                              ? Text(
                                  l10n.chatPhotoOpenFailed,
                                  style: const TextStyle(color: _control),
                                )
                              : const CircularProgressIndicator(),
                        ),
                ),
              ),
              if (_editing)
                _aboveKeyboard(_toolbar(l10n), opaque: false)
              else
                _aboveKeyboard(
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.paths.length > 1) _thumbnails(l10n),
                      if (_saveError)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Text(
                            l10n.chatPhotoSaveFailed,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      _captionBar(l10n, canSend: canSend),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// A rounded caption field and a round send button, as in a messenger.
  Widget _captionBar(AppLocalizations l10n, {required bool canSend}) {
    final primary = Theme.of(context).colorScheme.primary;
    const none = OutlineInputBorder(borderSide: BorderSide.none);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _field,
                borderRadius: BorderRadius.circular(26),
              ),
              child: TextField(
                controller: _caption,
                enabled: !_saving,
                minLines: 1,
                maxLines: 4,
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                textCapitalization: TextCapitalization.sentences,
                cursorColor: primary,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                decoration: InputDecoration(
                  hintText: l10n.composeToolsCaption,
                  hintStyle: const TextStyle(
                    color: Color(0xFF8E8E8B),
                    fontSize: 16,
                  ),
                  filled: false,
                  isDense: true,
                  border: none,
                  enabledBorder: none,
                  focusedBorder: none,
                  disabledBorder: none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 15,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox.square(
            dimension: 52,
            child: IconButton.filled(
              tooltip: l10n.chatPhotoSend,
              onPressed: canSend ? _send : null,
              style: IconButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: primary.withValues(alpha: .35),
                disabledForegroundColor: Colors.white60,
              ),
              icon: const Icon(Icons.send_rounded, size: 22),
            ),
          ),
        ],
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

        final origin = Offset(
          (constraints.maxWidth - size.width) / 2,
          (constraints.maxHeight - size.height) / 2,
        );

        // The text being edited sits in the full area rather than on the
        // photo, so that its corner handles stay tappable where they jut out
        // of the text, or of the photo.
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fromRect(
              rect: origin & size,
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.expand,
                children: [
                  RawImage(image: image, fit: BoxFit.fill),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: drawing
                        ? (details) {
                            if (_pickText(details.localPosition, size)) return;
                            if (_tool != PhotoTool.pen) return;
                            _startStroke(details.localPosition, size);
                            _finishStroke();
                          }
                        : null,
                    onPanStart: drawing
                        ? (details) => _startStroke(details.localPosition, size)
                        : null,
                    onPanUpdate: drawing
                        ? (details) =>
                              _updateStroke(details.localPosition, size)
                        : null,
                    onPanEnd: drawing ? (_) => _finishStroke() : null,
                    onPanCancel: drawing
                        ? () => setState(() => _points = const [])
                        : null,
                    child: CustomPaint(painter: PhotoMarkupPainter(marks)),
                  ),
                ],
              ),
            ),
            if (_textBounds case final bounds?)
              _editableText(bounds, size, origin),
          ],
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

  /// Room around the text for the handles centred on its corners.
  static const _handleRoom = 21.0;

  Widget _editableText(Rect bounds, Size imageSize, Offset origin) {
    final l10n = LocalizationHelper.of(context);
    final mark = _textMark(bounds);
    final rect = mark.layoutOn(imageSize).shift(origin);
    final style = mark.styleFor(imageSize);
    return Positioned.fromRect(
      rect: rect.inflate(_handleRoom),
      child: TextFieldTapRegion(
        child: Stack(
          children: [
            Positioned.fill(
              left: _handleRoom,
              top: _handleRoom,
              right: _handleRoom,
              bottom: _handleRoom,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white70, width: 1.5),
                  borderRadius: BorderRadius.circular(4),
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
            // On the lower corner, clear of the first letters.
            Positioned(
              left: 0,
              bottom: 0,
              child: _textHandle(
                icon: Icons.delete_outline_rounded,
                label: l10n.chatPhotoDeleteText,
                destructive: true,
                onTap: _discardText,
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: _textHandle(
                icon: Icons.open_with,
                label: l10n.chatPhotoMoveText,
                onMove: (delta) => _moveText(delta, imageSize),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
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
    ValueChanged<Offset>? onMove,
    VoidCallback? onTap,
    bool destructive = false,
  }) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: onTap != null,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onPanUpdate: onMove == null
              ? null
              : (details) => onMove(details.delta),
          child: SizedBox.square(
            dimension: 42,
            child: Center(
              child: CircleAvatar(
                radius: 13,
                backgroundColor: destructive
                    ? const Color(0xFFE5484D)
                    : Colors.white,
                foregroundColor: destructive ? Colors.white : Colors.black87,
                child: Icon(icon, size: 15),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolbar(AppLocalizations l10n) {
    final typing =
        _textBounds != null && MediaQuery.viewInsetsOf(context).bottom > 0;
    final selected = IconButton.styleFrom(
      foregroundColor: Colors.white,
      backgroundColor: Colors.white.withValues(alpha: .16),
    );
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
        child: Column(
          children: [
            // While typing, only the colours and the place button stay above
            // the keyboard, to leave the photo visible. The tools keep their
            // room, so that the photo does not change size.
            Visibility(
              visible: !typing,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: ColoredBox(
                color: Colors.black,
                child: SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        for (final (tool, icon, label) in tools)
                          IconButton(
                            tooltip: label,
                            isSelected: _tool == tool,
                            style: _tool == tool ? selected : null,
                            icon: Icon(icon),
                            onPressed: () => _chooseTool(tool),
                          ),
                        IconButton(
                          tooltip: l10n.chatPhotoUndo,
                          onPressed: _draft.isEmpty || _textBounds != null
                              ? null
                              : () => setState(
                                  () => _draft = _draft.sublist(
                                    0,
                                    _draft.length - 1,
                                  ),
                                ),
                          icon: const Icon(Icons.undo),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            ColoredBox(
              color: Colors.black,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                child: Column(
                  children: [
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
                                border: Border.all(
                                  color: _color == color
                                      ? Colors.white
                                      : Colors.white38,
                                  width: _color == color ? 2 : 1,
                                ),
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
                    // One height for both rows, so that choosing the text tool does
                    // not resize the photo.
                    SizedBox(
                      height: 52,
                      child: Center(
                        child: _textBounds != null
                            ? FilledButton.tonal(
                                onPressed: _text.text.trim().isEmpty
                                    ? null
                                    : _placeText,
                                child: Text(l10n.chatPhotoPlaceText),
                              )
                            : Wrap(
                                alignment: WrapAlignment.center,
                                children: [
                                  for (final (index, width) in _widths.indexed)
                                    IconButton(
                                      tooltip: widths[index],
                                      isSelected: _width == width,
                                      style: _width == width ? selected : null,
                                      onPressed: () =>
                                          setState(() => _width = width),
                                      icon: Icon(
                                        Icons.circle,
                                        size: 8.0 + index * 5,
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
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
