import 'package:flutter/material.dart';

import '../../../config/theme/design_tokens.dart';

/// Asks for a day, in a sheet drawn for this app.
///
/// The framework dialog put a heavy header over a hard black rule and a grey
/// surface; this keeps the same choices in a lighter layout: the chosen day
/// in large type, the month with its arrows, round days, and the two
/// actions at the bottom. Swiping sideways changes month too.
Future<DateTime?> showAppDatePicker(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  final first = DateUtils.dateOnly(firstDate);
  final last = DateUtils.dateOnly(lastDate);
  var initial = DateUtils.dateOnly(initialDate);
  if (initial.isBefore(first)) initial = first;
  if (initial.isAfter(last)) initial = last;
  return showModalBottomSheet<DateTime>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF242422)
        : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) =>
        _DatePickerSheet(initial: initial, first: first, last: last),
  );
}

class _DatePickerSheet extends StatefulWidget {
  const _DatePickerSheet({
    required this.initial,
    required this.first,
    required this.last,
  });

  final DateTime initial;
  final DateTime first;
  final DateTime last;

  @override
  State<_DatePickerSheet> createState() => _DatePickerSheetState();
}

class _DatePickerSheetState extends State<_DatePickerSheet> {
  late DateTime _selected = widget.initial;
  late DateTime _month = DateTime(widget.initial.year, widget.initial.month);

  DateTime get _firstMonth => DateTime(widget.first.year, widget.first.month);
  DateTime get _lastMonth => DateTime(widget.last.year, widget.last.month);

  bool get _canGoBack => _month.isAfter(_firstMonth);
  bool get _canGoForward => _month.isBefore(_lastMonth);

  void _shift(int months) {
    final next = DateTime(_month.year, _month.month + months);
    if (next.isBefore(_firstMonth) || next.isAfter(_lastMonth)) return;
    setState(() => _month = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strings = MaterialLocalizations.of(context);
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.55);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.onSurface.withValues(alpha: .16),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            strings.datePickerHelpText,
            style: theme.textTheme.labelLarge?.copyWith(color: muted),
          ),
          const SizedBox(height: 4),
          Text(
            _capitalized(strings.formatMediumDate(_selected)),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  _capitalized(strings.formatMonthYear(_month)),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              _MonthArrow(
                icon: Icons.chevron_left_rounded,
                tooltip: strings.previousMonthTooltip,
                onPressed: _canGoBack ? () => _shift(-1) : null,
              ),
              const SizedBox(width: 8),
              _MonthArrow(
                icon: Icons.chevron_right_rounded,
                tooltip: strings.nextMonthTooltip,
                onPressed: _canGoForward ? () => _shift(1) : null,
              ),
            ],
          ),
          const SizedBox(height: 14),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity.abs() < 200) return;
              _shift(velocity < 0 ? 1 : -1);
            },
            child: AnimatedSwitcher(
              duration: DesignTokens.durationNormal,
              child: _MonthGrid(
                key: ValueKey(_month),
                month: _month,
                selected: _selected,
                first: widget.first,
                last: widget.last,
                onSelected: (day) => setState(() => _selected = day),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: muted,
                    minimumSize: const Size.fromHeight(48),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(strings.cancelButtonLabel),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(_selected),
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    minimumSize: const Size.fromHeight(48),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(strings.okButtonLabel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _capitalized(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
}

class _MonthArrow extends StatelessWidget {
  const _MonthArrow({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 22),
      style: IconButton.styleFrom(
        backgroundColor: colors.onSurface.withValues(alpha: .06),
        foregroundColor: colors.onSurface,
        disabledForegroundColor: colors.onSurface.withValues(alpha: .22),
        fixedSize: const Size.square(36),
        minimumSize: const Size.square(36),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    super.key,
    required this.month,
    required this.selected,
    required this.first,
    required this.last,
    required this.onSelected,
  });

  final DateTime month;
  final DateTime selected;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strings = MaterialLocalizations.of(context);
    final firstWeekday = strings.firstDayOfWeekIndex; // 0 = Sunday.
    final narrow = strings.narrowWeekdays;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final offset =
        (DateTime(month.year, month.month).weekday % 7 - firstWeekday) % 7;
    final today = DateUtils.dateOnly(DateTime.now());
    final cells = <Widget>[
      for (var i = 0; i < 7; i++)
        Center(
          child: Text(
            narrow[(firstWeekday + i) % 7],
            style: theme.textTheme.labelMedium?.copyWith(
              color: DesignTokens.getTextColorWithOpacity(context, 0.45),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      for (var i = 0; i < offset; i++) const SizedBox.shrink(),
      for (var d = 1; d <= days; d++)
        _DayCell(
          day: DateTime(month.year, month.month, d),
          selected: DateUtils.isSameDay(
            selected,
            DateTime(month.year, month.month, d),
          ),
          today: DateUtils.isSameDay(
            today,
            DateTime(month.year, month.month, d),
          ),
          enabled:
              !DateTime(month.year, month.month, d).isBefore(first) &&
              !DateTime(month.year, month.month, d).isAfter(last),
          onSelected: onSelected,
          primary: colors.primary,
          onPrimary: colors.onPrimary,
        ),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 4,
      childAspectRatio: 1.05,
      padding: EdgeInsets.zero,
      children: cells,
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.selected,
    required this.today,
    required this.enabled,
    required this.onSelected,
    required this.primary,
    required this.onPrimary,
  });

  final DateTime day;
  final bool selected;
  final bool today;
  final bool enabled;
  final ValueChanged<DateTime> onSelected;
  final Color primary;
  final Color onPrimary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? onPrimary
        : !enabled
        ? DesignTokens.getTextColorWithOpacity(context, 0.24)
        : today
        ? primary
        : theme.colorScheme.onSurface;
    return Center(
      child: Semantics(
        selected: selected,
        button: enabled,
        child: InkResponse(
          onTap: enabled ? () => onSelected(day) : null,
          radius: 22,
          child: AnimatedContainer(
            duration: DesignTokens.durationFast,
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? primary : Colors.transparent,
              border: today && !selected
                  ? Border.all(color: primary.withValues(alpha: .6))
                  : null,
            ),
            child: Text(
              '${day.day}',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: color,
                fontWeight: selected || today
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
