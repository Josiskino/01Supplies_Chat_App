import 'package:flutter/material.dart';

import '../../../config/theme/design_tokens.dart';
import '../../../core/utils/localization_helper.dart';
import '../../../domain/entity/directory/directory_contact_entity.dart';

String contactKindLabel(AppLocalizations l10n, ContactKind kind) =>
    switch (kind) {
      ContactKind.driver => l10n.contactsKindDriver,
      ContactKind.vendor => l10n.contactsKindVendor,
      ContactKind.client => l10n.contactsKindClient,
      ContactKind.wattisend => l10n.contactsKindWattisend,
    };

/// Small outlined tag telling where a contact comes from.
class ContactKindChip extends StatelessWidget {
  const ContactKindChip({super.key, required this.kind});

  final ContactKind kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = switch (kind) {
      ContactKind.driver => scheme.primary,
      ContactKind.vendor => scheme.tertiary,
      ContactKind.client => Color.lerp(
        scheme.secondary,
        scheme.onSurface,
        0.40,
      )!,
      // The green of the channel these people write on.
      ContactKind.wattisend =>
        theme.brightness == Brightness.dark
            ? const Color(0xFF6BD3A1)
            : const Color(0xFF168354),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        border: Border.all(
          color: color.withValues(alpha: 0.65),
          width: DesignTokens.borderWidthThin,
        ),
      ),
      child: Text(
        contactKindLabel(LocalizationHelper.of(context), kind),
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
