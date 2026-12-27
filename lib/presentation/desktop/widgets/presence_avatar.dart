import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';

import '../../../config/theme/design_tokens.dart';
import '../../shared/models/conversation_view_data.dart';

/// Avatar avec pastille de présence.
///
/// Les initiales servent de repli quand aucune image n'est disponible — cas
/// majoritaire dans une messagerie interne, où peu de contacts ont une photo. Un
/// carré gris à leur place rendrait la liste illisible.
class PresenceAvatar extends StatelessWidget {
  const PresenceAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    this.presence = PresenceStatus.offline,
    this.size = DesignTokens.avatarM,
  });

  final String name;
  final String? avatarUrl;
  final PresenceStatus presence;
  final double size;

  /// Une ou deux initiales, selon ce que le nom fournit.
  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts.first.characters.first + parts.last.characters.first)
        .toUpperCase();
  }

  static const List<Color> _palette = [
    Color(0xFF6F52ED),
    Color(0xFFFF7D28),
    Color(0xFF2E9E6B),
    Color(0xFF3B7DD8),
    Color(0xFFD1487F),
    Color(0xFF9B6BD6),
    Color(0xFFC2871B),
  ];

  /// Couleur dérivée du nom : stable d'un rendu à l'autre, et deux contacts
  /// voisins dans la liste ont peu de chances de partager la même teinte.
  ///
  /// Exposée : d'autres éléments doivent s'accorder à la pastille — le halo de
  /// parole, par exemple, qui doit paraître émaner de l'avatar et non lui être
  /// posé dessus.
  static Color colorForName(String name) =>
      _palette[name.hashCode.abs() % _palette.length];

  Color _avatarColor(BuildContext context) => colorForName(name);

  /// A customer known only by their number has no initials.
  static final _phoneNumber = RegExp(r'^\+?[0-9][0-9 ]+$');

  Widget _buildInitials(bool isDark, Color color) => Center(
    child: _phoneNumber.hasMatch(name.trim())
        ? Icon(
            Iconsax.user,
            size: size * 0.46,
            color: isDark ? Colors.white : color,
          )
        : Text(
            _initials,
            style: TextStyle(
              color: isDark ? Colors.white : color,
              fontSize: size * 0.36,
              fontWeight: FontWeight.w600,
            ),
          ),
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = _avatarColor(context);
    final dotSize = (size * 0.28).clamp(8.0, 14.0);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: isDark ? 0.28 : 0.16),
            ),
            alignment: Alignment.center,
            child: avatarUrl != null && avatarUrl!.isNotEmpty
                ? ClipOval(
                    child: CachedNetworkImage(
                      imageUrl: avatarUrl!,
                      memCacheWidth:
                          (size * MediaQuery.devicePixelRatioOf(context))
                              .ceil()
                              .clamp(1, 512),
                      memCacheHeight:
                          (size * MediaQuery.devicePixelRatioOf(context))
                              .ceil()
                              .clamp(1, 512),
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => _buildInitials(isDark, color),
                      errorWidget: (_, _, _) => _buildInitials(isDark, color),
                    ),
                  )
                : _buildInitials(isDark, color),
          ),
          if (presence.isVisible)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: dotSize,
                height: dotSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: switch (presence) {
                    PresenceStatus.online => const Color(0xFF2ECC71),
                    PresenceStatus.away => const Color(0xFFF5A623),
                    PresenceStatus.offline => Colors.transparent,
                  },
                  // Le liseré reprend la couleur du fond de la carte : c'est ce
                  // qui détache la pastille de l'avatar sans ajouter d'ombre.
                  border: Border.all(
                    color: Theme.of(context).colorScheme.surface,
                    width: 2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Badge numérique ou textuel de la colonne de navigation.
class WorkspaceBadge extends StatelessWidget {
  const WorkspaceBadge({super.key, this.count = 0, this.label});

  final int count;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTextBadge = label != null && label!.isNotEmpty;

    if (!isTextBadge && count <= 0) return const SizedBox.shrink();

    // Un badge textuel signale une nouveauté (accent), un compteur signale une
    // charge de travail (neutre) : deux couleurs, deux significations.
    final background = isTextBadge
        ? theme.colorScheme.primary
        : theme.colorScheme.primary.withValues(
            alpha: DesignTokens.opacityBackground15,
          );
    final foreground = isTextBadge
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: DesignTokens.borderRadiusPill,
      ),
      child: Text(
        isTextBadge ? label! : (count > 99 ? '99+' : '$count'),
        style: theme.textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
          fontSize: 10,
        ),
      ),
    );
  }
}
