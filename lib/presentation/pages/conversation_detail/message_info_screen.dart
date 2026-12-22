import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/constants/app_images.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/utils/chat_date_formatter.dart';
import '../../../core/utils/localization_helper.dart';

/// One step of a message's journey: sent, delivered, read.
class MessageInfoStep {
  const MessageInfoStep({
    required this.icon,
    required this.label,
    this.color,
    this.at,
  });

  final IconData icon;
  final String label;

  /// Tint of the icon; the read step takes the receipt colour.
  final Color? color;

  /// When the step happened; null shows a dash, as for a message not yet
  /// read.
  final DateTime? at;
}

class MessageInfoArgs {
  const MessageInfoArgs({required this.preview, required this.steps});

  /// The message as the thread shows it, without its gestures.
  final Widget preview;
  final List<MessageInfoStep> steps;
}

/// The delivery of one message, on a screen of its own.
///
/// The bubble sits on the thread's background, so that the reader sees which
/// message the details are about, and the steps follow in a card below.
class MessageInfoScreen extends ConsumerWidget {
  const MessageInfoScreen({super.key, required this.args});

  final MessageInfoArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return ref
        .watch(platformUiProvider)
        .shell
        .buildPage(
          title: l.threadToolsInfo,
          body: ListView(
            padding: EdgeInsets.zero,
            children: [
              // The bubble on the thread's own background.
              DecoratedBox(
                decoration: BoxDecoration(
                  image: DecorationImage(
                    image: AssetImage(
                      dark
                          ? AppImages.chatPatternDark
                          : AppImages.chatPatternLight,
                    ),
                    repeat: ImageRepeat.repeat,
                    alignment: Alignment.topLeft,
                    opacity: dark ? 0.5 : 0.55,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: IgnorePointer(child: args.preview),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
                child: Material(
                  color: dark ? const Color(0xFF242422) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < args.steps.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            indent: 56,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: .08,
                            ),
                          ),
                        _StepTile(step: args.steps[i]),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.step});

  final MessageInfoStep step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.55);
    final at = step.at?.toLocal();
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Icon(step.icon, size: 22, color: step.color ?? muted),
      title: Text(
        step.label,
        style: theme.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w500,
          color: theme.colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        at == null
            ? '—'
            : '${ChatDateFormatter.dayLabel(at)}, '
                  '${ChatDateFormatter.timeLabel(at)}',
        style: theme.textTheme.bodyMedium?.copyWith(color: muted),
      ),
    );
  }
}
