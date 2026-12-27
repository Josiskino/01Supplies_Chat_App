import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../config/theme/apple_type.dart';
import '../../../../config/theme/design_tokens.dart';
import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/utils/chat_formatting.dart';
import '../../../../core/utils/chat_link.dart';
import '../../../../core/utils/chat_message_links.dart';
import '../../../../core/utils/chat_contact_message.dart';
import '../../../../core/utils/chat_location_message.dart';
import '../../../widgets/chat/chat_contact_card.dart';
import '../../../widgets/chat/chat_location_widgets.dart';
import '../../../desktop/widgets/presence_avatar.dart';
import '../../../widgets/profile_photo/tappable_avatar.dart';
import '../../../shared/models/conversation_view_data.dart';
import 'chat_link_preview.dart';
import 'chat_phone_actions.dart';
import 'document_tile.dart';
import 'message_choices.dart';
import 'photo_stack.dart';
import 'sticker_message.dart';
import 'sticky_date_list.dart';
import 'voice_note_bubble.dart';
import 'widest_column.dart';

/// Bulle de message, présentation mobile.
///
/// Suit les conventions de Messages sur iOS :
/// - l'avatar n'accompagne que les messages **reçus**, jamais les siens ;
/// - il n'apparaît que sur la **dernière** bulle d'une série, celle qui porte
///   l'ergot — les précédentes sont simplement décalées ;
/// - le nom de l'auteur coiffe la **première** bulle d'une série ;
/// - il n'y a pas d'horodatage par message, seulement des séparateurs de jour.
///
/// Ce groupement n'est pas cosmétique : sans lui, une rafale de cinq messages
/// affiche cinq avatars et cinq noms, et le fil devient illisible.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.isFirstOfGroup,
    required this.isLastOfGroup,
    this.showStatus = false,
    this.isPreview = false,
    this.starred = false,
    this.forwarded = false,
    this.showAuthorAlways = false,
    this.refreshVoiceSource,
    this.resolveVoiceSource,
    this.onTapQuote,
    this.onOpenGallery,
    this.onOpenSticker,
    this.onRetryImages,
    this.onOpenDocument,
    this.onSaveDocument,
    this.onOpenLocation,
    this.onContact,
    this.uploadProgress,
    this.contactName = '',
    this.avatarTappable = true,
  });

  final ChatMessageData message;

  /// Première bulle d'une série du même auteur : porte le nom.
  final bool isFirstOfGroup;

  /// Dernière bulle d'une série : porte l'avatar et l'ergot.
  final bool isLastOfGroup;

  /// Affiche le libellé d'acheminement sous la bulle.
  ///
  /// Réservé au **dernier** message émis du fil : iOS n'en montre qu'un, et le
  /// répéter transformerait la colonne de droite en litanie de « Distribué ».
  final bool showStatus;
  final bool starred;
  final bool forwarded;

  /// Le menu contextuel montre une copie non interactive du message.
  final bool isPreview;
  final bool showAuthorAlways;
  final Future<String?> Function()? refreshVoiceSource;
  final Future<String?> Function(String source)? resolveVoiceSource;

  /// Appelé au tap sur la citation, avec l'identifiant du message d'origine.
  final ValueChanged<String>? onTapQuote;

  /// Appelé au tap sur un lot de photos, avec toutes les images du message.
  final ValueChanged<List<String>>? onOpenGallery;

  /// Touching a sticker.
  final VoidCallback? onOpenSticker;

  /// Renews the links of this message's pictures before they load again.
  final Future<void> Function()? onRetryImages;

  /// Downloads and opens a document attached to the message.
  final DocumentAction? onOpenDocument;

  /// Desktop only: saves a copy of a document where the user chooses.
  final DocumentAction? onSaveDocument;

  /// Tap or long press on a location card; null leaves the card inert (e.g.
  /// the context menu preview).
  final ValueChanged<ChatLocation>? onOpenLocation;

  /// Buttons of a contact card; null leaves them inert.
  final void Function(ChatContact contact, ChatContactAction action)? onContact;

  /// Upload progress of a pending outgoing attachment.
  final ValueListenable<double>? uploadProgress;

  final String contactName;

  /// False for copies of a bubble (e.g. the context menu preview): only the
  /// bubble in the thread opens the author's photo, which keeps Hero tags
  /// unique.
  final bool avatarTappable;

  static const double _reactionOverlap = 3;

  static const double _avatarSize = 28;

  /// Avatar column: the avatar's tap target, which also spaces it from the
  /// bubble.
  static const double _avatarGutter = TappableAvatar.minTapTarget;

  /// Role shown in the profile photo viewer. Read without asserting: the
  /// bubble does not otherwise need translations (and is shown without them
  /// in isolated previews).
  String? _roleLabel(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final role = message.senderRole;
    if (l10n == null || role == null) return null;
    return profilePhotoRoleLabel(l10n, [role]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isOutgoing = message.isOutgoing;
    final status = message.isMine && !isPreview ? message.status : null;
    final timeLabel = message.edited
        ? '${AppLocalizations.of(context)?.chatMessageEdited ?? 'Modifié'} ${message.timeLabel}'
              .trim()
        : message.timeLabel;
    final location = message.location;
    final contacts = message.contacts;
    final choices = message.choices;
    final links = location == null && !message.isVoice && !message.isTyping
        ? ChatLink.extract(message.text).toList(growable: false)
        : const <ChatLink>[];
    final previewUri = isPreview ? null : links.firstOrNull?.uri;
    final hasLink = previewUri != null;

    // Un message qui n'est **que** des photos n'a pas de bulle : le fond coloré
    // s'y réduirait à un liseré autour de l'aperçu.
    final hasBubble =
        !message.hasAttachments ||
        message.text.isNotEmpty ||
        message.isVoice ||
        message.hasDocuments ||
        message.isTyping ||
        message.replyTo != null;

    final background = isOutgoing
        ? theme.colorScheme.primary
        : (isDark ? const Color(0xFF2C2C34) : const Color(0xFFE9E9EB));
    final foreground = isOutgoing
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurface;

    // Use a soft periwinkle on violet and ink blue on the lighter dark-mode bubble.
    final linkColor = isOutgoing
        ? (isDark ? const Color(0xFF1C2050) : const Color(0xFFDCE5FF))
        : (isDark ? const Color(0xFFA9BFE4) : const Color(0xFF375C98));

    // The lighter violet in dark mode needs a deeper shade of orange.
    final disclosureColor = isOutgoing
        ? (isDark ? const Color(0xFF3D210E) : const Color(0xFFFFD3B5))
        : Color.lerp(theme.colorScheme.secondary, foreground, 0.43)!;

    // Le coin resserré marque la direction du message, et seulement sur la
    // dernière bulle : c'est ce qui soude visuellement une série.
    const round = Radius.circular(20);
    const tight = Radius.circular(6);
    final radius = BorderRadius.only(
      topLeft: round,
      topRight: round,
      bottomLeft: !isOutgoing && isLastOfGroup ? tight : round,
      bottomRight: isOutgoing && isLastOfGroup ? tight : round,
    );

    return Padding(
      padding: EdgeInsets.only(
        left: DesignTokens.spaceM,
        right: DesignTokens.spaceM,
        top: isFirstOfGroup ? DesignTokens.spaceM : 2,
        bottom: 2,
      ),
      child: Column(
        crossAxisAlignment: isOutgoing
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (starred || forwarded)
            Padding(
              padding: EdgeInsets.only(
                left: isOutgoing ? 0 : _avatarGutter + DesignTokens.spaceM,
                bottom: 2,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (starred)
                    Icon(
                      Icons.star_rounded,
                      size: 15,
                      color: theme.colorScheme.secondary,
                      semanticLabel: AppLocalizations.of(
                        context,
                      )?.threadToolsFavorites,
                    ),
                  if (forwarded) ...[
                    Icon(
                      Icons.shortcut,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    Text(
                      AppLocalizations.of(context)?.threadToolsForwarded ?? '',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (message.senderName != null &&
              (showAuthorAlways || (!isOutgoing && isFirstOfGroup)))
            Padding(
              padding: EdgeInsets.only(
                left: isOutgoing ? 0 : _avatarGutter + DesignTokens.spaceM,
                bottom: 3,
              ),
              child: Text(
                message.senderName!,
                style: theme.textTheme.labelSmall
                    ?.merge(AppleType.caption2)
                    .copyWith(
                      color: DesignTokens.getTextColorWithOpacity(context, 0.5),
                    ),
              ),
            ),
          Row(
            mainAxisAlignment: isOutgoing
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isOutgoing)
                SizedBox(
                  width: _avatarGutter,
                  // La gouttière est réservée même sans avatar : sans elle, les
                  // bulles d'une même série ne seraient pas alignées.
                  child: isLastOfGroup
                      ? TappableAvatar(
                          photoUrl: message.avatarUrl,
                          name: message.senderName ?? contactName,
                          roleLabel: _roleLabel(context),
                          // One Hero per message: an author appears
                          // many times in the thread.
                          heroTag: 'profile-photo:message:${message.id}',
                          alignment: Alignment.bottomLeft,
                          enabled: avatarTappable,
                          child: PresenceAvatar(
                            name: message.senderName ?? contactName,
                            avatarUrl: message.avatarUrl,
                            size: _avatarSize,
                          ),
                        )
                      : null,
                ),
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    // Une bulle qui traverse tout l'écran empêche de distinguer
                    // l'émetteur d'un coup d'œil.
                    maxWidth: (MediaQuery.sizeOf(context).width * 0.72).clamp(
                      0.0,
                      hasLink && !GoogleMapsLink.matches(previewUri)
                          ? 360.0
                          : double.infinity,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: isOutgoing
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Les photos sont posées **hors** de la bulle, comme
                      // dans Messages : un lot d'images enfermé dans un
                      // fond coloré paraîtrait encadré, et le fond
                      // n'apporte rien à un contenu qui porte déjà le sien.
                      if (message.isSticker && message.hasAttachments)
                        StickerMessage(
                          path: message.attachments.first,
                          alignEnd: isOutgoing,
                          onTap: onOpenSticker,
                          onMissing: onRetryImages,
                          meta: hasBubble || timeLabel.isEmpty
                              ? null
                              : _BubbleTime(
                                  label: timeLabel,
                                  status: status,
                                  foreground: Colors.white,
                                ),
                        )
                      else if (message.hasAttachments)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: hasBubble ? DesignTokens.spaceS : 0,
                          ),
                          child: PhotoStack(
                            images: message.attachments,
                            // Le voile de chargement vit sur la pile
                            // elle-même, pas sur le composer.
                            isUploading:
                                message.status == MessageStatus.sending,
                            // Sans bulle, l'heure n'a aucune ligne où se
                            // glisser : la pile la pose sur la photo, à la
                            // place que sa géométrie lui laisse.
                            timeLabel: hasBubble ? null : timeLabel,
                            timeTrailing: status == null
                                ? null
                                : _Receipt(
                                    status: status,
                                    foreground: Colors.white,
                                  ),
                            onTap: () =>
                                onOpenGallery?.call(message.attachments),
                            onRetry: onRetryImages,
                          ),
                        ),
                      if (hasBubble)
                        _ChoicesFrame(
                          choices: choices,
                          foreground: foreground,
                          interactive: !isPreview,
                          padding: hasLink
                              ? const EdgeInsets.fromLTRB(3, 3, 3, 7)
                              : location != null
                              ? const EdgeInsets.fromLTRB(4, 4, 4, 6)
                              : contacts.isNotEmpty
                              ? const EdgeInsets.fromLTRB(4, 4, 4, 0)
                              : EdgeInsets.symmetric(
                                  horizontal: DesignTokens.spaceM + 2,
                                  vertical: message.isVoice
                                      ? 6
                                      : DesignTokens.spaceS + 2,
                                ),
                          decoration: BoxDecoration(
                            color: background,
                            borderRadius: radius,
                          ),
                          // As wide as its widest part, so that the time
                          // and receipt reach the bottom-right corner even
                          // under a wider quote or link preview.
                          child: WidestColumn(
                            children: [
                              if (choices?.header case final header?)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    header,
                                    style: theme.textTheme.bodyMedium!
                                        .merge(AppleType.headline)
                                        .copyWith(color: foreground),
                                  ),
                                ),
                              if (message.replyTo != null)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: DesignTokens.spaceS,
                                  ),
                                  child: _QuotedMessage(
                                    reply: message.replyTo!,
                                    foreground: foreground,
                                    isMine: isOutgoing,
                                    onTap: onTapQuote,
                                  ),
                                ),
                              for (final document in message.documents)
                                DocumentTile(
                                  document: document,
                                  foreground: foreground,
                                  isUploading:
                                      message.status == MessageStatus.sending,
                                  uploadProgress: uploadProgress,
                                  onOpen: onOpenDocument,
                                  onSave: onSaveDocument,
                                ),
                              if (message.isTyping)
                                const TypingDots()
                              else if (location != null)
                                ChatLocationCard(
                                  location: location,
                                  title:
                                      AppLocalizations.of(
                                        context,
                                      )?.chatLocationTitle ??
                                      ChatLocation.label,
                                  textColor: foreground,
                                  metaColor: foreground.withValues(alpha: 0.6),
                                  meta: timeLabel.isEmpty
                                      ? null
                                      : _BubbleTime(
                                          label: timeLabel,
                                          status: status,
                                          foreground: foreground,
                                        ),
                                  width: 232,
                                  onTap: onOpenLocation == null
                                      ? null
                                      : () => onOpenLocation!(location),
                                  onLongPress: onOpenLocation == null
                                      ? null
                                      : () => onOpenLocation!(location),
                                )
                              else if (contacts.isNotEmpty)
                                ChatContactCards(
                                  contacts: contacts,
                                  textColor: foreground,
                                  meta: timeLabel.isEmpty
                                      ? null
                                      : _BubbleTime(
                                          label: timeLabel,
                                          status: status,
                                          foreground: foreground,
                                        ),
                                  onAction: onContact,
                                )
                              else if (message.isVoice)
                                VoiceNoteBubble(
                                  messageId: message.id,
                                  voice: message.voice!,
                                  refreshSource: refreshVoiceSource,
                                  resolveSource: resolveVoiceSource,
                                  foreground: foreground,
                                  // Sur une bulle émise, l'accent de marque se
                                  // confondrait avec son fond : la partie lue est donc
                                  // peinte dans la couleur du texte.
                                  accent: isOutgoing
                                      ? foreground
                                      : theme.colorScheme.primary,
                                )
                              else if (message.text.isNotEmpty ||
                                  !message.hasDocuments) ...[
                                if (hasLink) ChatLinkPreview(uri: previewUri),
                                Padding(
                                  padding: hasLink
                                      ? const EdgeInsets.fromLTRB(7, 5, 7, 0)
                                      : EdgeInsets.zero,
                                  child: _TextWithTime(
                                    status: status,
                                    key: ValueKey(message.id),
                                    isPreview: isPreview,
                                    // A question reads whole above its
                                    // buttons.
                                    previewLines: choices == null ? 6 : 24,
                                    text: message.text,
                                    links: links,
                                    linkColor: linkColor,
                                    disclosureColor: disclosureColor,
                                    timeLabel: timeLabel,
                                    foreground: foreground,
                                  ),
                                ),
                              ],
                              if (choices?.footer case final footer?)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    footer,
                                    style: theme.textTheme.labelSmall
                                        ?.merge(AppleType.footnote)
                                        .copyWith(
                                          color: foreground.withValues(
                                            alpha: 0.7,
                                          ),
                                        ),
                                  ),
                                ),
                              // Les bulles sans texte portent leur heure en
                              // dessous : il n'y a pas de ligne dans laquelle la
                              // glisser.
                              if ((message.isVoice ||
                                      (message.hasDocuments &&
                                          message.text.isEmpty)) &&
                                  timeLabel.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: _BubbleTime(
                                      label: timeLabel,
                                      status: status,
                                      foreground: foreground,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (message.reaction case final emoji?)
            Padding(
              padding: EdgeInsets.only(
                right: isOutgoing ? DesignTokens.spaceM : 0,
                left: isOutgoing ? 0 : _avatarGutter + DesignTokens.spaceM,
              ),
              child: Transform.translate(
                offset: const Offset(0, -_reactionOverlap),
                child: _ReactionChip(
                  key: ValueKey(emoji),
                  emoji: emoji,
                  isDark: isDark,
                ),
              ),
            ),
          if (message.isMine &&
              (showStatus || message.status == MessageStatus.failed))
            Padding(
              padding: const EdgeInsets.only(
                right: DesignTokens.spaceXs,
                top: 2,
              ),
              child: _StatusLabel(
                status: message.status,
                timeLabel: message.timeLabel,
              ),
            ),
        ],
      ),
    );
  }
}

/// The coloured bubble, with the buttons of the message across its bottom.
class _ChoicesFrame extends StatelessWidget {
  const _ChoicesFrame({
    required this.choices,
    required this.foreground,
    required this.interactive,
    required this.padding,
    required this.decoration,
    required this.child,
  });

  final ChatChoices? choices;
  final Color foreground;
  final bool interactive;
  final EdgeInsets padding;
  final BoxDecoration decoration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final choices = this.choices;
    if (choices == null) {
      return Container(padding: padding, decoration: decoration, child: child);
    }
    return DecoratedBox(
      decoration: decoration,
      child: WidestColumn(
        children: [
          Padding(padding: padding, child: child),
          MessageChoices(
            choices: choices,
            foreground: foreground,
            interactive: interactive,
          ),
        ],
      ),
    );
  }
}

/// Libellé d'acheminement, sous le dernier message émis.
class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.status, required this.timeLabel});

  final MessageStatus status;
  final String timeLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // L'heure n'est plus reprise ici : chaque bulle porte la sienne. La
    // répéter juste en dessous donnait deux fois la même information à deux
    // pixels d'écart.
    final subtle = DesignTokens.getTextColorWithOpacity(context, 0.45);

    // « Envoyé » n'est pas nommé : c'est l'état par défaut d'un message parti,
    // et l'annoncer ne répond à aucune question que le lecteur se pose.
    final (label, color) = switch (status) {
      MessageStatus.sending => ('Envoi…', subtle),
      MessageStatus.sent => (null, subtle),
      MessageStatus.delivered => ('Distribué', subtle),
      MessageStatus.read => ('Lu', subtle),
      MessageStatus.failed => ('Non distribué', theme.colorScheme.error),
    };

    if (label == null) return const SizedBox.shrink();

    return Text(
      label,
      style: theme.textTheme.labelSmall
          ?.merge(AppleType.caption2)
          .copyWith(
            color: color,
            fontWeight: status == MessageStatus.failed
                ? FontWeight.w600
                : FontWeight.w400,
          ),
    );
  }
}

/// Pastille de réaction, posée à cheval sur le bord bas de la bulle.
///
/// Chevaucher plutôt que suivre : détachée sous la bulle, la pastille flottait
/// entre deux messages sans qu'on sache lequel elle qualifiait. C'est la
/// disposition d'iOS et de WhatsApp, et elle répond seule à la question.
class _ReactionChip extends StatefulWidget {
  const _ReactionChip({super.key, required this.emoji, required this.isDark});

  final String emoji;
  final bool isDark;

  @override
  State<_ReactionChip> createState() => _ReactionChipState();
}

class _ReactionChipState extends State<_ReactionChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  )..forward();

  late final Animation<double> _scale = CurvedAnimation(
    parent: _controller,
    // Rebond à l'arrivée : la réaction est un accusé de réception, elle doit se
    // voir sans qu'on ait à la chercher. Une apparition en fondu seul passerait
    // inaperçue sur une pastille de cette taille.
    curve: Curves.elasticOut,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: FadeTransition(
        opacity: _controller.drive(CurveTween(curve: Curves.easeOut)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF2C2C34) : Colors.white,
            borderRadius: DesignTokens.borderRadiusPill,
            // Anneau de la couleur du fond : c'est lui qui détache la pastille
            // de la bulle qu'elle recouvre.
            border: Border.all(
              color: Theme.of(context).scaffoldBackgroundColor,
              width: 2,
            ),
          ),
          child: Text(widget.emoji, style: const TextStyle(fontSize: 13)),
        ),
      ),
    );
  }
}

/// The other side's bubble while they type: three bouncing dots, faded in.
class TypingBubble extends StatelessWidget {
  const TypingBubble({super.key});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - t)),
          child: child,
        ),
      ),
      child: Semantics(
        container: true,
        label: AppLocalizations.of(context)?.chatTypingLabel,
        liveRegion: true,
        child: const ChatBubble(
          message: ChatMessageData(
            id: 'typing',
            text: '',
            timeLabel: '',
            isMine: false,
            isTyping: true,
          ),
          isFirstOfGroup: true,
          isLastOfGroup: true,
          avatarTappable: false,
        ),
      ),
    );
  }
}

/// Three dots bouncing one after the other, as a native messenger shows a
/// reply being typed.
class TypingDots extends StatefulWidget {
  const TypingDots({super.key});

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = DesignTokens.getTextColorWithOpacity(context, 0.5);

    return SizedBox(
      width: 36,
      height: 18,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(3, (index) {
              // Each dot starts a sixth of a cycle after the previous one, so
              // the wave reads from left to right; it then rests.
              final phase = (_controller.value - index * 0.16) % 1.0;
              final lift = phase < .5
                  ? Curves.easeInOut.transform(1 - (phase * 4 - 1).abs())
                  : 0.0;
              return Transform.translate(
                offset: Offset(0, -5 * lift),
                child: Opacity(
                  opacity: 0.45 + 0.55 * lift,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

/// Séparateur de jour, centré dans le fil.
class ChatDayDivider extends StatelessWidget {
  const ChatDayDivider({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: DesignTokens.spaceL,
        horizontal: DesignTokens.spaceL,
      ),
      child: Center(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall
              ?.merge(AppleType.footnote)
              .copyWith(
                fontWeight: FontWeight.w600,
                color: DesignTokens.getTextColorWithOpacity(context, 0.45),
              ),
        ),
      ),
    );
  }
}

/// Extrait du message cité, en tête d'une bulle de réponse.
///
/// Un filet vertical et un fond légèrement contrasté : c'est la convention
/// partagée par WhatsApp, Messages et Slack, et elle se lit sans légende.
class _QuotedMessage extends StatelessWidget {
  const _QuotedMessage({
    required this.reply,
    required this.foreground,
    required this.isMine,
    this.onTap,
  });

  final ChatReplyPreview reply;
  final Color foreground;
  final bool isMine;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // La citation vit *dans* la bulle : ses couleurs dérivent du texte de
    // celle-ci, sinon une réponse émise porterait un bloc clair sur fond
    // violet.
    final tint = foreground.withValues(alpha: 0.12);

    return GestureDetector(
      // Toucher la citation ramène au message d'origine : c'est le geste que
      // tout le monde essaie, et sans lui la citation n'est qu'une image.
      onTap: reply.messageId == null
          ? null
          : () => onTap?.call(reply.messageId!),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: tint,
          borderRadius: DesignTokens.borderRadiusS,
          border: BorderDirectional(
            start: BorderSide(
              color: foreground.withValues(alpha: 0.5),
              width: 3,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              reply.author,
              style: theme.textTheme.labelSmall
                  ?.merge(AppleType.caption2)
                  .copyWith(
                    fontWeight: FontWeight.w600,
                    color: foreground.withValues(alpha: 0.9),
                  ),
            ),
            const SizedBox(height: 1),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (reply.isVoice) ...[
                  Icon(
                    CupertinoIcons.mic_fill,
                    size: 11,
                    color: foreground.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 3),
                ],
                Flexible(
                  child: Text(
                    reply.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall
                        ?.merge(AppleType.caption1)
                        .copyWith(color: foreground.withValues(alpha: 0.65)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Texte d'un message suivi de son heure, à la manière de WhatsApp.
///
/// L'heure se glisse **dans** la bulle, en bout de dernière ligne quand la place
/// le permet, sinon sur une ligne à elle. C'est obtenu en réservant un blanc à
/// la fin du texte, puis en y posant l'heure : sans cette réserve, l'heure
/// recouvrirait les derniers mots.
///
/// Un simple `Row` ne conviendrait pas — il mettrait l'heure à côté du bloc de
/// texte entier, et une bulle de trois lignes se retrouverait avec son heure
/// centrée verticalement à droite, loin de la fin du message.
class _TextWithTime extends StatefulWidget {
  const _TextWithTime({
    super.key,
    required this.isPreview,
    required this.previewLines,
    required this.text,
    required this.links,
    required this.status,
    required this.linkColor,
    required this.disclosureColor,
    required this.timeLabel,
    required this.foreground,
  });

  final bool isPreview;

  /// Lines shown before « Voir plus ».
  final int previewLines;
  final String text;
  final List<ChatLink> links;
  final MessageStatus? status;
  final Color linkColor;
  final Color disclosureColor;
  final String timeLabel;
  final Color foreground;

  @override
  State<_TextWithTime> createState() => _TextWithTimeState();
}

class _TextWithTimeState extends State<_TextWithTime> {
  int get _previewLines => widget.previewLines;
  bool _expanded = false;
  double? _lastHeight;
  bool _anchorTop = false;

  final _recognizers = <TapGestureRecognizer>[];
  List<InlineSpan> _spans = const [];

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(covariant _TextWithTime oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _expanded = false;
      _lastHeight = null;
      _anchorTop = false;
    }
    if (oldWidget.text != widget.text ||
        oldWidget.linkColor != widget.linkColor ||
        oldWidget.isPreview != widget.isPreview) {
      _parse();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  void _parse() {
    _disposeRecognizers();
    final text = widget.text;
    final spans = <InlineSpan>[];
    void addFormatted(String segment) {
      var offset = 0;
      for (final marker in ChatFormatting.pattern.allMatches(segment)) {
        if (marker.start > offset) {
          spans.add(TextSpan(text: segment.substring(offset, marker.start)));
        }
        spans.add(
          TextSpan(
            text: marker[2],
            style: switch (marker[1]) {
              '*' => const TextStyle(fontWeight: FontWeight.w700),
              '_' => const TextStyle(fontStyle: FontStyle.italic),
              _ => const TextStyle(decoration: TextDecoration.lineThrough),
            },
          ),
        );
        offset = marker.end;
      }
      if (offset < segment.length) {
        spans.add(TextSpan(text: segment.substring(offset)));
      }
    }

    var start = 0;
    final links = widget.isPreview
        ? widget.links
        : ChatMessageLinks.inline(text, widget.links);
    for (final match in links) {
      if (match.start > start) {
        addFormatted(text.substring(start, match.start));
      }
      final recognizer = TapGestureRecognizer()
        ..onTap = () => match.uri.isScheme('tel')
            ? showChatPhoneActions(context, match.label, match.uri)
            : openChatLink(context, match.uri);
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: match.label,
          recognizer: recognizer,
          mouseCursor: SystemMouseCursors.click,
          style: TextStyle(
            color: widget.linkColor,
            decoration: TextDecoration.underline,
            decorationColor: widget.linkColor,
            decorationThickness: 1.15,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
      start = match.start + match.label.length;
    }
    if (start < text.length) addFormatted(text.substring(start));
    _spans = spans;
  }

  void _toggle() {
    // Once the user has scrolled past the opening lines, keep the bottom
    // of the bubble in view while folding it back up.
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    final box = context.findRenderObject()! as RenderBox;
    _anchorTop =
        !_expanded ||
        box.localToGlobal(Offset.zero, ancestor: viewport).dy >= 0;
    setState(() => _expanded = !_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium!
        .merge(AppleType.body)
        .copyWith(color: widget.foreground);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Mesurer le texte avec ses liens, sans compter la place de l'heure.
        final painter = TextPainter(
          text: TextSpan(style: style, children: _spans),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: _previewLines,
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        final collapsedHeight = painter.height;
        if (overflows && _expanded) {
          painter
            ..maxLines = null
            ..layout(maxWidth: constraints.maxWidth);
        }
        final targetHeight = painter.height;
        painter.dispose();
        return overflows
            ? _longMessage(context, style, collapsedHeight, targetHeight)
            : _inlineText(context, style);
      },
    );
  }

  Widget _longMessage(
    BuildContext context,
    TextStyle style,
    double collapsedHeight,
    double targetHeight,
  ) {
    final l10n = AppLocalizations.of(context);
    final expanded = _expanded && !widget.isPreview;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TweenAnimationBuilder<double>(
          key: ValueKey(widget.text),
          tween: Tween(end: targetHeight),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : DesignTokens.durationNormal,
          curve: DesignTokens.curveDefault,
          child: Text.rich(TextSpan(children: _spans), style: style),
          builder: (context, height, child) {
            final previous = _lastHeight;
            _lastHeight = height;
            if (_anchorTop && previous != null && height != previous) {
              StickyDateList.anchorResize(context, height - previous);
            }
            if (height == targetHeight) _anchorTop = false;
            if (!expanded && height <= collapsedHeight) {
              return Text.rich(
                TextSpan(children: _spans),
                style: style,
                maxLines: _previewLines,
                overflow: TextOverflow.ellipsis,
              );
            }
            // Keep all lines laid out while closing so they disappear
            // progressively at the moving edge, including during a reversal.
            return ClipRect(
              child: SizedBox(
                height: height,
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: child,
                ),
              ),
            );
          },
        ),
        Wrap(
          alignment: widget.isPreview
              ? WrapAlignment.end
              : WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: DesignTokens.spaceS,
          children: [
            if (!widget.isPreview)
              Semantics(
                expanded: expanded,
                child: TextButton(
                  onPressed: _toggle,
                  style: TextButton.styleFrom(
                    foregroundColor: widget.disclosureColor,
                    textStyle: Theme.of(context).textTheme.labelLarge
                        ?.merge(AppleType.subheadline)
                        .copyWith(fontWeight: FontWeight.w500),
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, DesignTokens.heightButtonSmall),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    expanded
                        ? l10n?.chatShowLess ?? 'Voir moins'
                        : l10n?.chatShowMore ?? 'Voir plus',
                  ),
                ),
              ),
            if (widget.timeLabel.isNotEmpty)
              _BubbleTime(
                label: widget.timeLabel,
                status: widget.status,
                foreground: widget.foreground,
              ),
          ],
        ),
      ],
    );
  }

  Widget _inlineText(BuildContext context, TextStyle style) {
    final timeLabel = widget.timeLabel;
    final foreground = widget.foreground;
    if (timeLabel.isEmpty) {
      return Text.rich(TextSpan(children: _spans), style: style);
    }

    return Stack(
      children: [
        Text.rich(
          TextSpan(
            children: [
              ..._spans,
              // Blanc réservé à l'heure. `WidgetSpan` plutôt qu'une suite
              // d'espaces : la largeur est exacte quelle que soit la police, là
              // où des espaces varient d'une plateforme à l'autre.
              WidgetSpan(
                child: SizedBox(width: _reservedWidth(context), height: 1),
              ),
            ],
          ),
          style: style,
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: _BubbleTime(
            label: timeLabel,
            foreground: foreground,
            status: widget.status,
          ),
        ),
      ],
    );
  }

  /// Largeur du blanc, mesurée sur l'heure elle-même.
  double _reservedWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: widget.timeLabel,
        style: AppleType.caption2.copyWith(fontWeight: FontWeight.w400),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    // Quelques points de marge : collée au dernier mot, l'heure se lirait comme
    // la suite du message.
    final width = painter.width + 10 + (widget.status == null ? 0 : 20);
    painter.dispose();
    return width;
  }
}

/// Horodatage discret, dans la bulle.
class _BubbleTime extends StatelessWidget {
  const _BubbleTime({
    required this.label,
    required this.foreground,
    this.status,
  });
  final MessageStatus? status;

  final String label;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.merge(AppleType.caption2)
              .copyWith(color: foreground.withValues(alpha: 0.72)),
        ),
        if (status case final value?)
          _Receipt(status: value, foreground: foreground),
      ],
    );
  }
}

class _Receipt extends StatelessWidget {
  const _Receipt({required this.status, required this.foreground});
  final MessageStatus status;
  final Color foreground;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (icon, label) = switch (status) {
      MessageStatus.sent => (Icons.done, l10n?.threadToolsSent),
      MessageStatus.delivered => (Icons.done_all, l10n?.threadToolsDelivered),
      MessageStatus.read => (Icons.done_all, l10n?.threadToolsRead),
      MessageStatus.sending => (Icons.access_time, null),
      MessageStatus.failed => (Icons.error_outline, null),
    };
    final readColor = foreground.computeLuminance() > 0.5
        ? const Color(0xFF9DEAFF)
        : const Color(0xFF003F72);
    return Padding(
      padding: const EdgeInsets.only(left: 3),
      child: Icon(
        icon,
        size: 16,
        semanticLabel: label,
        color: status == MessageStatus.read
            ? readColor
            : foreground.withValues(alpha: 0.76),
      ),
    );
  }
}
