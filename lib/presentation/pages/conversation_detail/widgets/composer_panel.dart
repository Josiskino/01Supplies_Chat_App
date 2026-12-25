import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/material.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/utils/localization_helper.dart';

typedef DraftInsertion = void Function(String text, {bool wrap});

/// What takes the place of the keyboard under the message field: the emojis,
/// and the stickers where they exist.
class ComposerPanel extends StatefulWidget {
  const ComposerPanel({
    super.key,
    required this.controller,
    required this.onInsert,
    this.stickers,
  });

  final TextEditingController controller;

  /// Inserts a marker or a command, then goes back to the keyboard.
  final DraftInsertion onInsert;
  final Widget? stickers;

  @override
  State<ComposerPanel> createState() => _ComposerPanelState();
}

class _ComposerPanelState extends State<ComposerPanel> {
  /// The tab last used, for the next time the panel opens.
  static bool _onStickers = true;

  Config? _config;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Built once: the picker starts over when it receives another one.
    final colors = Theme.of(context).colorScheme;
    final muted = DesignTokens.getTextColorWithOpacity(context, .45);
    _config = Config(
      height: null,
      locale: Localizations.localeOf(context),
      checkPlatformCompatibility:
          defaultTargetPlatform == TargetPlatform.android,
      emojiViewConfig: EmojiViewConfig(
        columns: 8,
        emojiSizeMax: 28,
        backgroundColor: Colors.transparent,
        noRecents: Text(
          LocalizationHelper.of(context).reactionsNoRecent,
          style: TextStyle(color: muted),
        ),
      ),
      categoryViewConfig: CategoryViewConfig(
        initCategory: Category.SMILEYS,
        backgroundColor: Colors.transparent,
        indicatorColor: colors.primary,
        iconColor: muted,
        iconColorSelected: colors.primary,
        backspaceColor: muted,
        dividerColor: Colors.transparent,
        recentTabBehavior: RecentTabBehavior.RECENT,
        // The keyboard is away: something has to erase.
        extraTab: CategoryExtraTab.BACKSPACE,
      ),
      bottomActionBarConfig: const BottomActionBarConfig(enabled: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stickers = widget.stickers;
    final showing = stickers != null && _onStickers;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: stickers == null
              ? _tools()
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final (label, icon, value) in [
                      ('Emojis', const Icon(Icons.mood, size: 22), false),
                      ('Stickers', const StickerIcon(size: 21), true),
                    ])
                      _Tab(
                        label: label,
                        icon: icon,
                        selected: showing == value,
                        onTap: () => setState(() => _onStickers = value),
                      ),
                  ],
                ),
        ),
        if (stickers != null && !showing) _tools(),
        Expanded(
          child: showing
              ? stickers
              : EmojiPicker(
                  textEditingController: widget.controller,
                  config: _config!,
                ),
        ),
      ],
    );
  }

  Widget _tools() {
    final l10n = LocalizationHelper.of(context);
    return SizedBox(
      height: 40,
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (marker, icon, label) in [
                ('*', Icons.format_bold, l10n.composeToolsBold),
                ('_', Icons.format_italic, l10n.composeToolsItalic),
                ('~', Icons.strikethrough_s, l10n.composeToolsStrike),
              ])
                IconButton(
                  tooltip: label,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => widget.onInsert(marker, wrap: true),
                  icon: Icon(icon, size: 21),
                ),
              TextButton.icon(
                onPressed: () => widget.onInsert('/'),
                label: Text(l10n.composeToolsQuick),
                icon: const Icon(Icons.bolt_outlined, size: 19),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Widget icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Tooltip(
        message: label,
        child: Material(
          color: selected
              ? colors.primary.withValues(alpha: .12)
              : Colors.transparent,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 7),
              child: IconTheme(
                data: IconThemeData(
                  color: selected
                      ? colors.primary
                      : DesignTokens.getTextColorWithOpacity(context, .55),
                ),
                child: icon,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A smiling sticker with a peeling corner, as people know it from WhatsApp.
class StickerIcon extends StatelessWidget {
  const StickerIcon({super.key, this.size = 22, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _StickerPainter(
      color ?? IconTheme.of(context).color ?? const Color(0xFF000000),
    ),
  );
}

class _StickerPainter extends CustomPainter {
  const _StickerPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a grid of 24.
    canvas.scale(size.width / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const corner = Radius.circular(5.5);
    canvas
      ..drawPath(
        Path()
          ..moveTo(13.5, 21)
          ..lineTo(8.5, 21)
          ..arcToPoint(const Offset(3, 15.5), radius: corner)
          ..lineTo(3, 8.5)
          ..arcToPoint(const Offset(8.5, 3), radius: corner)
          ..lineTo(15.5, 3)
          ..arcToPoint(const Offset(21, 8.5), radius: corner)
          ..lineTo(21, 13.5)
          ..close(),
        line,
      )
      // The peeling corner.
      ..drawPath(
        Path()
          ..moveTo(13.5, 21)
          ..lineTo(13.5, 17.5)
          ..arcToPoint(
            const Offset(17.5, 13.5),
            radius: const Radius.circular(4),
          )
          ..lineTo(21, 13.5),
        line,
      )
      ..drawPath(
        Path()
          ..moveTo(7.6, 12.6)
          ..quadraticBezierTo(8.6, 15.4, 11.4, 15.6),
        line,
      );
    final eye = Paint()..color = color;
    canvas
      ..drawCircle(const Offset(8.7, 8.7), 1.25, eye)
      ..drawCircle(const Offset(14.6, 8.7), 1.25, eye);
  }

  @override
  bool shouldRepaint(_StickerPainter old) => old.color != color;
}
