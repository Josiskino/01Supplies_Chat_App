import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../../config/theme/apple_type.dart';
import '../../../config/theme/design_tokens.dart';
import '../../../core/utils/localization_helper.dart';
import '../../shared/models/conversation_view_data.dart';
import '../../desktop/widgets/presence_avatar.dart';
import '../../widgets/profile_photo/tappable_avatar.dart';
import '../../widgets/inbox/conversation_title.dart';
import 'widgets/conversation_online_status.dart';

/// En-tête du fil : retour, avatar, nom, puis les actions.
///
/// Remplace la barre de navigation, dont la zone de début est trop étroite pour
/// ce contenu sur les deux plateformes.
class ConversationHeader extends StatelessWidget {
  const ConversationHeader({
    required this.conversation,
    required this.onBack,
    super.key,
    this.avatar,
    this.subtitle,
    this.onMore,
    this.onProfile,
    required this.isApple,
    this.callAction,
    this.peerRole,
    this.peerOnline = false,
    this.onlineLabel = 'En ligne',
  });

  final ConversationListItemData conversation;

  final Widget? avatar;
  final String? subtitle;
  final VoidCallback? onBack;

  /// Receives the context of the button, for the menu to open over it.
  final void Function(BuildContext anchor)? onMore;
  final VoidCallback? onProfile;
  final bool isApple;
  final Widget? callAction;
  final String? peerRole;
  final bool peerOnline;
  final String onlineLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + DesignTokens.spaceS,
        bottom: DesignTokens.spaceS,
        left: DesignTokens.spaceS,
        right: DesignTokens.spaceS,
      ),
      decoration: BoxDecoration(
        // Aplat opaque : le fil défile juste en dessous, et un en-tête
        // translucide laisserait les bulles le traverser.
        color: !isApple && !isDark
            ? Colors.white
            : theme.scaffoldBackgroundColor,
        border: Border(
          bottom: BorderSide(
            color: DesignTokens.getBorderColor(isDark, opacity: 0.12),
            width: DesignTokens.borderWidthThin,
          ),
        ),
      ),
      // Pas de `mainAxisSize.min` : la rangée doit accepter la largeur qu'on lui
      // donne pour que le nom s'y ellipse.
      child: Row(
        children: [
          if (onBack != null)
            GestureDetector(
              onTap: onBack,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                // Marge à droite du chevron : seul, il fait 26 px, très en deçà de
                // la cible de 44 pt attendue sur iOS.
                padding: const EdgeInsets.only(right: DesignTokens.spaceXs),
                child: Icon(
                  CupertinoIcons.chevron_back,
                  size: 24,
                  color: isApple
                      ? theme.colorScheme.primary
                      : (isDark ? theme.colorScheme.onSurface : Colors.black),
                ),
              ),
            ),
          avatar ??
              TappableAvatar(
                photoUrl: conversation.avatarUrl,
                name: conversation.name,
                roleLabel: peerRole,
                heroTag: 'profile-photo:header:${conversation.id}',
                child: PresenceAvatar(
                  name: conversation.name,
                  avatarUrl: conversation.avatarUrl,
                  // No presence dot here: "online" is already written under the
                  // name, and two green marks side by side said it twice.
                  // 38 et non 30 : en dessous, la pastille ne tient plus son rang face
                  // au nom en `headline` (17 pt gras) et l'en-tête paraît déséquilibré.
                  // C'est aussi l'ordre de grandeur retenu par Messages et WhatsApp.
                  size: 38,
                ),
              ),
          const SizedBox(width: DesignTokens.spaceS),
          // `Expanded` et non `Flexible` : le second laisse le nom à sa largeur
          // naturelle, et l'action de droite venait alors se coller au texte au
          // lieu de rester au bord de l'en-tête.
          Expanded(
            child: GestureDetector(
              // Le nom mène à la fiche du contact, comme sur iOS.
              onTap: onProfile,
              behavior: HitTestBehavior.opaque,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConversationTitle(
                    name: conversation.name,
                    nameStyle: theme.textTheme.titleMedium
                        ?.merge(AppleType.headline)
                        .copyWith(
                          fontSize: 16,
                          height: 21 / 16,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  if (subtitle case final label?)
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    )
                  else if (peerRole != null || peerOnline)
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (peerRole != null)
                          Text(peerRole!, style: theme.textTheme.bodySmall),
                        ConversationOnlineStatus(
                          online: peerOnline,
                          label: onlineLabel,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          ?callAction,
          if (onMore case final showMenu?)
            Builder(
              builder: (anchor) => IconButton(
                tooltip: LocalizationHelper.of(context).threadToolsMore,
                onPressed: () => showMenu(anchor),
                icon: Icon(
                  isApple ? CupertinoIcons.ellipsis : Icons.more_vert_rounded,
                  size: DesignTokens.iconM,
                  color: DesignTokens.getTextColorWithOpacity(context, 0.7),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
