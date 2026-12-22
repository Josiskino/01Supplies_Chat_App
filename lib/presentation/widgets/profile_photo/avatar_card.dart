import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:iconsax/iconsax.dart';

import '../../../core/constants/app_ui_route.dart';
import '../../../core/utils/localization_helper.dart';
import '../app_network_image.dart';
import 'profile_photo_viewer.dart';

/// Shows a person's photo in a square card over the inbox, as a native
/// messenger does when its list avatar is tapped.
///
/// Tapping the photo opens it full screen, above the card; closing the
/// viewer comes back to the card. The bar under the photo opens the
/// conversation, starts a call when [onCall] is given, or opens the contact
/// screen. Without a photo, the card shows a
/// placeholder and the photo is not tappable.
Future<void> showAvatarCard(
  BuildContext context, {
  required String name,
  required String heroTag,
  required VoidCallback onMessage,
  String? photoUrl,
  String? roleLabel,
  VoidCallback? onCall,
  VoidCallback? onInfo,
}) {
  final l = LocalizationHelper.of(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: l.cancel,
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (dialogContext, _, _) => _AvatarCard(
      name: name,
      photoUrl: photoUrl,
      roleLabel: roleLabel,
      heroTag: heroTag,
      onMessage: () {
        Navigator.of(dialogContext).pop();
        onMessage();
      },
      onCall: onCall == null
          ? null
          : () {
              Navigator.of(dialogContext).pop();
              onCall();
            },
      onInfo: onInfo == null
          ? null
          : () {
              Navigator.of(dialogContext).pop();
              onInfo();
            },
    ),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: .86, end: 1).animate(curved),
          alignment: const Alignment(0, -.45),
          child: child,
        ),
      );
    },
  );
}

class _AvatarCard extends StatelessWidget {
  const _AvatarCard({
    required this.name,
    required this.photoUrl,
    required this.roleLabel,
    required this.heroTag,
    required this.onMessage,
    required this.onCall,
    required this.onInfo,
  });

  final String name;
  final String? photoUrl;
  final String? roleLabel;
  final String heroTag;
  final VoidCallback onMessage;
  final VoidCallback? onCall;
  final VoidCallback? onInfo;

  @override
  Widget build(BuildContext context) {
    final l = LocalizationHelper.of(context);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final url = photoUrl?.trim();
    final viewable = isViewablePhotoUrl(url);
    // Neutral grey, as in the app bars: the bar is a set of tools, not a
    // call to action.
    final iconColor = dark ? const Color(0xFFA6A6A3) : const Color(0xFF6B6B69);
    final side = (MediaQuery.sizeOf(context).shortestSide * .72).clamp(
      220.0,
      320.0,
    );

    Widget photo = viewable
        ? AppNetworkImage(url: url, fit: BoxFit.cover, cacheWidth: 900)
        : ColoredBox(
            color: dark ? const Color(0xFF3A3A38) : const Color(0xFFDADAD8),
            child: Icon(
              Iconsax.user,
              size: side * .42,
              color: dark ? const Color(0xFF8E8E8B) : Colors.white,
            ),
          );
    if (viewable) {
      photo = Semantics(
        button: true,
        label: l.profilePhotoViewLabel(name),
        child: GestureDetector(
          onTap: () => context.push(
            AppUiRoute.profilePhotoViewer,
            extra: ProfilePhotoViewerArgs(
              photoUrl: url!,
              name: name,
              heroTag: heroTag,
              roleLabel: roleLabel,
            ).toExtra(),
          ),
          child: Hero(
            tag: heroTag,
            flightShuttleBuilder: profilePhotoFlightShuttle,
            child: photo,
          ),
        ),
      );
    }

    return Align(
      alignment: const Alignment(0, -.45),
      child: Material(
        color: dark ? const Color(0xFF242422) : Colors.white,
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        elevation: 12,
        shadowColor: Colors.black45,
        child: SizedBox(
          width: side,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: side,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    photo,
                    // The name over the top of the photo, on a soft shade.
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x8C000000), Color(0x00000000)],
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 22),
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 52,
                child: Row(
                  children: [
                    Expanded(
                      child: IconButton(
                        tooltip: l.avatarCardMessage,
                        onPressed: onMessage,
                        icon: Icon(Iconsax.message, color: iconColor),
                      ),
                    ),
                    if (onCall != null)
                      Expanded(
                        child: IconButton(
                          tooltip: l.contactCall,
                          onPressed: onCall,
                          icon: Icon(Iconsax.call, color: iconColor),
                        ),
                      ),
                    if (onInfo != null)
                      Expanded(
                        child: IconButton(
                          tooltip: l.contactInfoTitle,
                          onPressed: onInfo,
                          icon: Icon(Iconsax.info_circle, color: iconColor),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
