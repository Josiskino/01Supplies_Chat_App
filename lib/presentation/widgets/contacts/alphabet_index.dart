import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The letters of a list sorted from A to Z, along its right edge.
///
/// Touching a letter, or sliding over them, goes to its section. A letter
/// nobody is filed under stays faint and leads to the next one that has
/// someone. Only the section on screen has the colour of the app.
class AlphabetIndex extends StatefulWidget {
  const AlphabetIndex({
    super.key,
    required this.available,
    required this.current,
    required this.onLetter,
  });

  static const letters = [
    '#',
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
    'K',
    'L',
    'M',
    'N', //
    'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
  ];

  static const double width = 28;

  final Set<String> available;

  /// Letter of the section on screen.
  final String? current;
  final ValueChanged<String> onLetter;

  @override
  State<AlphabetIndex> createState() => _AlphabetIndexState();
}

class _AlphabetIndexState extends State<AlphabetIndex> {
  /// Letter under the finger, shown large next to it.
  int? _touched;

  void _touch(double y, double extent) {
    final index = (y / extent).floor().clamp(
      0,
      AlphabetIndex.letters.length - 1,
    );
    if (index == _touched) return;
    setState(() => _touched = index);
    HapticFeedback.selectionClick();
    _go(index);
  }

  void _go(int index) {
    const letters = AlphabetIndex.letters;
    final target =
        letters.skip(index).where(widget.available.contains).firstOrNull ??
        letters.take(index).where(widget.available.contains).lastOrNull;
    if (target != null) widget.onLetter(target);
  }

  void _release() => setState(() => _touched = null);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        const letters = AlphabetIndex.letters;
        final extent = (constraints.maxHeight / letters.length).clamp(
          8.0,
          20.0,
        );
        final touched = _touched;
        return Center(
          child: SizedBox(
            width: AlphabetIndex.width,
            height: extent * letters.length,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) =>
                      _touch(details.localPosition.dy, extent),
                  onTapUp: (_) => _release(),
                  onTapCancel: _release,
                  onVerticalDragStart: (details) =>
                      _touch(details.localPosition.dy, extent),
                  onVerticalDragUpdate: (details) =>
                      _touch(details.localPosition.dy, extent),
                  onVerticalDragEnd: (_) => _release(),
                  onVerticalDragCancel: _release,
                  child: Column(
                    children: [
                      for (final (index, letter) in letters.indexed)
                        Semantics(
                          button: true,
                          selected: letter == widget.current,
                          onTap: () => _go(index),
                          child: SizedBox(
                            width: AlphabetIndex.width,
                            height: extent,
                            child: Center(
                              child: Text(
                                letter,
                                // Bound to the height of the list, not to the
                                // text size of the phone.
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                  fontSize: (extent * 0.72).clamp(7.0, 12.0),
                                  height: 1,
                                  fontWeight: FontWeight.w700,
                                  color: letter == widget.current
                                      ? colors.primary
                                      : colors.onSurface.withValues(
                                          alpha:
                                              widget.available.contains(letter)
                                              ? 0.62
                                              : 0.24,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (touched != null)
                  Positioned(
                    right: AlphabetIndex.width + 12,
                    top: extent * (touched + 0.5) - 26,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.primary,
                          ),
                          child: Text(
                            letters[touched],
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: colors.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
