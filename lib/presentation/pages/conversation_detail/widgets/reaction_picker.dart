import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../config/theme/design_tokens.dart';
import '../../../../core/utils/localization_helper.dart';

/// Lets the reader react with any emoji, beyond the six of the quick bar.
///
/// Returns the chosen emoji, or null when the sheet is dismissed.
Future<String?> showReactionPicker(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: dark ? const Color(0xFF242422) : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => const _ReactionPickerSheet(),
  );
}

class _ReactionPickerSheet extends StatelessWidget {
  const _ReactionPickerSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final surface = dark ? const Color(0xFF242422) : Colors.white;
    final muted = DesignTokens.getTextColorWithOpacity(context, 0.45);
    final l = LocalizationHelper.of(context);
    final height = MediaQuery.sizeOf(context).height * 0.5;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: colors.onSurface.withValues(alpha: .16),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: height,
          child: EmojiPicker(
            onEmojiSelected: (_, emoji) =>
                Navigator.of(context).pop(emoji.emoji),
            config: Config(
              height: height,
              locale: Localizations.localeOf(context),
              // The glyph check runs a platform call per emoji at start-up,
              // which delayed the first frame of the sheet noticeably.
              checkPlatformCompatibility:
                  defaultTargetPlatform == TargetPlatform.android,
              emojiViewConfig: EmojiViewConfig(
                columns: 8,
                emojiSizeMax: 30,
                backgroundColor: surface,
                noRecents: Text(
                  l.reactionsNoRecent,
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
              ),
              categoryViewConfig: CategoryViewConfig(
                backgroundColor: surface,
                indicatorColor: colors.onSurface,
                iconColor: muted,
                iconColorSelected: colors.onSurface,
                dividerColor: Colors.transparent,
                recentTabBehavior: RecentTabBehavior.RECENT,
                extraTab: CategoryExtraTab.SEARCH,
              ),
              bottomActionBarConfig: const BottomActionBarConfig(
                enabled: false,
              ),
              searchViewConfig: SearchViewConfig(
                backgroundColor: surface,
                buttonIconColor: muted,
                hintText: l.reactionsSearch,
              ),
              skinToneConfig: SkinToneConfig(
                dialogBackgroundColor: surface,
                indicatorColor: muted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
