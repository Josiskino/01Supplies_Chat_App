import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show ScrollCacheExtent, RenderSliverList;

import '../../../../config/theme/apple_type.dart';
import '../../../../config/theme/design_tokens.dart';
import '../../../../core/utils/chat_date_formatter.dart';

/// Un message prêt à être posé dans [StickyDateList].
class DatedMessage {
  const DatedMessage({required this.sentAt, required this.child});

  /// Sert au regroupement par jour et au libellé du séparateur.
  final DateTime sentAt;

  /// La bulle, déjà construite par l'écran : la liste ne connaît pas le message.
  final Widget child;
}

/// Fil de discussion avec séparateurs de jour et pilule de date flottante.
///
/// Deux mécanismes distincts, souvent confondus :
///
/// - un **séparateur** est inséré dans le flux à chaque changement de jour, et
///   défile avec les messages ;
/// - une **pilule flottante** reste en haut pendant le défilement et affiche le
///   jour du groupe en cours de lecture, puis s'efface une seconde après l'arrêt.
///
/// Sans la seconde, remonter une longue conversation fait perdre le repère
/// temporel dès que le séparateur sort de l'écran.
///
/// Portage du comportement de l'app cliente, avec la présentation d'iOS : pilule
/// de verre plutôt qu'un aplat gris, et libellé en Footnote.
class StickyDateList extends StatefulWidget {
  const StickyDateList({
    super.key,
    required this.messages,
    required this.now,
    this.controller,
    this.padding = EdgeInsets.zero,
    this.restorationId,
  });

  /// Messages en ordre **chronologique croissant**, le plus ancien d'abord.
  final List<DatedMessage> messages;

  /// Heure courante, injectée : les libellés sont relatifs, et « Aujourd'hui »
  /// cesse d'être vrai à minuit. La passer permet aussi de la figer en test.
  final DateTime now;

  final ScrollController? controller;
  final EdgeInsets padding;
  final String? restorationId;

  /// In a reversed list, growing a bubble moves its first line upwards.
  /// Compensate in the same layout pass, before the next frame is painted.
  static void anchorResize(BuildContext context, double delta) {
    final state = context.findAncestorStateOfType<_StickyDateListState>();
    if (state == null) return;
    state._resizeFrame = WidgetsBinding.instance.currentFrameTimeStamp;
    state._resizeDelta = delta;
  }

  @override
  State<StickyDateList> createState() => _StickyDateListState();
}

class _StickyDateListState extends State<StickyDateList> {
  final GlobalKey _viewportKey = GlobalKey();
  final Map<int, GlobalKey> _headerKeys = {};
  final GlobalKey _rowsKey = GlobalKey();
  final List<String> _dayByRow = [];

  Duration? _resizeFrame;
  double _resizeDelta = 0;

  double _takeResizeDelta() {
    if (_resizeFrame != WidgetsBinding.instance.currentFrameTimeStamp) return 0;
    _resizeFrame = null;
    return _resizeDelta;
  }

  String? _label;
  bool _visible = false;
  Timer? _hideTimer;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  /// Construit les enfants et relève au passage la position de chaque
  /// séparateur, qui servira à décider du libellé de la pilule.
  List<Widget> _buildChildren() {
    _dayByRow.clear();
    final out = <Widget>[];
    int? lastDay;
    String currentLabel = '';

    for (final message in widget.messages) {
      final day = ChatDateFormatter.dayKey(
        message.sentAt,
      ).millisecondsSinceEpoch;
      if (lastDay != day) {
        final key = _headerKeys.putIfAbsent(day, GlobalKey.new);
        final label = ChatDateFormatter.dayLabel(
          message.sentAt,
          now: widget.now,
        );
        currentLabel = label;
        _dayByRow.add(label);
        out.add(
          KeyedSubtree(
            key: key,
            child: DatePill(label: label),
          ),
        );
        lastDay = day;
      }
      _dayByRow.add(currentLabel);
      out.add(message.child);
    }

    // `reverse: true` ancre le fil sur le dernier message sans piloter de
    // contrôleur : la liste est donc fournie à l'envers.
    return out.reversed.toList();
  }

  bool _labelPending = false;

  void _scheduleLabel() {
    if (_labelPending) return;
    _labelPending = true;
    // A history page may change the viewport during layout. Wait for the
    // final frame geometry before reading the day separators' transforms.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _labelPending = false;
      if (mounted) _onScroll();
    });
  }

  void _onScroll() {
    _hideTimer?.cancel();
    _updateLabel();
    if (!_visible) setState(() => _visible = true);
    _hideTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  // A long day can span many screens. Its separator may be unmounted, so
  // use the top visible row, walking only the sliver's small set of children.
  void _updateLabel() {
    final viewport = _viewportKey.currentContext?.findRenderObject();
    final rows = _rowsKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox ||
        rows is! RenderSliverList ||
        !viewport.attached ||
        !rows.attached ||
        !viewport.hasSize) {
      return;
    }
    final top = viewport.localToGlobal(Offset.zero).dy;
    var child = rows.lastChild;
    while (child != null) {
      if (child.hasSize &&
          child.localToGlobal(Offset.zero).dy + child.size.height > top + 1) {
        final index = _dayByRow.length - 1 - rows.indexOf(child);
        if (index < 0 || index >= _dayByRow.length) return;
        final day = _dayByRow[index];
        if (_label != day) setState(() => _label = day);
        return;
      }
      child = rows.childBefore(child);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      key: _viewportKey,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is ScrollStartNotification || n is ScrollUpdateNotification) {
              _scheduleLabel();
            }
            return false;
          },
          child: CustomScrollView(
            restorationId: widget.restorationId,
            controller: widget.controller,
            reverse: true,
            // A short thread must still accept the pull-to-refresh drag.
            physics: _ThreadPhysics(_takeResizeDelta),
            scrollCacheExtent: const ScrollCacheExtent.pixels(800),
            slivers: [
              SliverPadding(
                padding: widget.padding,
                sliver: SliverList.list(
                  key: _rowsKey,
                  children: _buildChildren(),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: DesignTokens.spaceS,
          left: 0,
          right: 0,
          // La pilule ne doit intercepter aucun geste : elle flotte au-dessus
          // de bulles qui restent cliquables.
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _visible && _label != null ? 1 : 0,
              duration: DesignTokens.durationNormal,
              child: Center(
                child: _label == null
                    ? const SizedBox.shrink()
                    : DatePill(label: _label!, floating: true),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Pilule de date — « Aujourd'hui », « Hier », « Jeudi », « 26 juin 2026 ».
class DatePill extends StatelessWidget {
  const DatePill({super.key, required this.label, this.floating = false});

  final String label;

  /// Variante flottante : plus contrastée et ombrée, puisqu'elle se superpose
  /// aux bulles au lieu de reposer sur le fond du fil.
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: DesignTokens.spaceM),
        padding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.spaceM,
          vertical: 5,
        ),
        decoration: BoxDecoration(
          color: floating
              ? Color.alphaBlend(
                  theme.colorScheme.onSurface.withValues(
                    alpha: isDark ? .1 : .04,
                  ),
                  theme.colorScheme.surface,
                )
              : theme.colorScheme.onSurface.withValues(
                  alpha: isDark ? .10 : .06,
                ),
          borderRadius: DesignTokens.borderRadiusPill,
          boxShadow: floating
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 7,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall
              ?.merge(AppleType.footnote)
              .copyWith(
                fontWeight: FontWeight.w600,
                color: DesignTokens.getTextColorWithOpacity(context, 0.6),
              ),
        ),
      ),
    );
  }
}

class _ThreadPhysics extends AlwaysScrollableScrollPhysics {
  const _ThreadPhysics(this.takeResizeDelta, {super.parent});

  final double Function() takeResizeDelta;

  @override
  _ThreadPhysics applyTo(ScrollPhysics? ancestor) =>
      _ThreadPhysics(takeResizeDelta, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    final delta = takeResizeDelta();
    if (delta != 0 && !isScrolling) {
      return (newPosition.pixels + delta).clamp(
        newPosition.minScrollExtent,
        newPosition.maxScrollExtent,
      );
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}
