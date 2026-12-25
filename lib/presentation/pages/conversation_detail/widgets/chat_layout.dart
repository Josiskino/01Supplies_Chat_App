import 'package:flutter/material.dart';
import '../../../../core/constants/app_images.dart';
import '../../../../core/utils/chat_date_formatter.dart';
import '../../../shared/models/conversation_view_data.dart';

/// Décor commun aux fils de discussion. À placer dans la pile des messages.
class ChatPattern extends StatelessWidget {
  const ChatPattern({super.key});
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          // Discret : le motif doit se deviner derrière les bulles,
          // pas concurrencer le texte qu'elles portent.
          opacity: isDark ? 0.5 : 0.55,
          child: Image.asset(
            isDark ? AppImages.chatPatternDark : AppImages.chatPatternLight,
            // Répété plutôt qu'étiré : une image unique déformée sur
            // un iPad n'aurait plus rien du dessin d'origine.
            repeat: ImageRepeat.repeat,
            alignment: Alignment.topLeft,
          ),
        ),
      ),
    );
  }
}

/// Détermine si l'entrée [index] ouvre ou ferme une série du même auteur.
///
/// Une série est rompue par un changement d'auteur **ou** par un changement de
/// jour : deux messages du même auteur séparés par une nuit ne forment pas un
/// bloc.
({bool isFirst, bool isLast}) chatGroupPosition(
  List<ChatMessageData> messages,
  int index,
) {
  final current = messages[index];

  bool sameGroup(int other) {
    if (other < 0 || other >= messages.length) return false;
    final m = messages[other];
    if (m.isOutgoing != current.isOutgoing || m.senderId != current.senderId) {
      return false;
    }
    if (m.sentAt == null || current.sentAt == null) return true;
    return ChatDateFormatter.dayKey(m.sentAt!) ==
        ChatDateFormatter.dayKey(current.sentAt!);
  }

  return (isFirst: !sameGroup(index - 1), isLast: !sameGroup(index + 1));
}
