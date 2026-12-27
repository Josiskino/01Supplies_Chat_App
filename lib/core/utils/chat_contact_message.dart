import 'package:flutter/foundation.dart';

import 'chat_location_message.dart';

/// Someone whose contact card is shared in a chat message.
///
/// Like a position (see [ChatLocation]), a card travels as a plain `text`
/// message, the only kind the messaging backend stores for it:
///
/// ```text
/// 👤 Afi Mensah
/// +228 90 11 22 33            <- one line per number
/// ```
///
/// Older versions, the other 01 Supplies apps and the notifications show that
/// text as is. This version recognises it with [tryParse] and draws a card.
/// WhatsApp has contact cards of its own: they are read into the same format.
@immutable
class ChatContact {
  const ChatContact({required this.name, required this.phones});

  final String name;
  final List<String> phones;

  /// Marker opening each card, the same in every language.
  static const String marker = '👤';

  /// What Wattisend accepts as a name.
  static const int maxNameLength = 120;

  static final _phone = RegExp(r'^\+?[0-9][0-9() .-]{5,38}$');

  /// The number as people read it: `+228 90 11 22 33`.
  ///
  /// Accounts keep `90112233`, `22890112233` or `0022890112233` for the same
  /// line. A number of eight digits is a number of Togo; WhatsApp only
  /// recognises it with its country.
  static String phoneLabel(String raw) {
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.length == 8) digits = '228$digits';
    if (RegExp(r'^228[0-9]{8}$').hasMatch(digits)) {
      final pairs = digits
          .substring(3)
          .replaceAllMapped(RegExp('..'), (pair) => ' ${pair[0]}');
      return '+228$pairs';
    }
    if (RegExp(r'^1[0-9]{10}$').hasMatch(digits)) {
      return '+1 ${digits.substring(1, 4)} ${digits.substring(4, 7)} '
          '${digits.substring(7)}';
    }
    return digits.length >= 9 && digits.length <= 15 ? '+$digits' : raw.trim();
  }

  /// `tel:` form of a number, without its spaces.
  static Uri phoneUri(String phone) =>
      Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^+0-9]'), ''));

  /// The cards of [content], or none when it holds anything else.
  static List<ChatContact> parse(String? content) {
    if (content == null || !content.trimLeft().startsWith(marker)) {
      return const [];
    }
    final cards = <ChatContact>[];
    for (final block in content.trim().split(RegExp(r'\n\s*\n'))) {
      final lines = [
        for (final line in block.split('\n'))
          if (line.trim().isNotEmpty) line.trim(),
      ];
      if (lines.length < 2 || !lines.first.startsWith(marker)) return const [];
      final phones = lines.sublist(1);
      if (!phones.every(_phone.hasMatch)) return const [];
      final name = lines.first.substring(marker.length).trim();
      cards.add(
        ChatContact(name: name.isEmpty ? phones.first : name, phones: phones),
      );
    }
    return cards;
  }

  /// The name, or the number of someone known by it only, as people read it.
  String get displayName => _phone.hasMatch(name) ? phoneLabel(name) : name;

  /// The name on one line, as short as it has to be.
  static String cleanName(String name) {
    final line = name.replaceAll(RegExp(r'\s+'), ' ').trim();
    final runes = line.runes;
    return runes.length <= maxNameLength
        ? line
        : String.fromCharCodes(runes.take(maxNameLength)).trimRight();
  }

  /// Message content to send.
  String encode() => ['$marker ${cleanName(name)}', ...phones].join('\n');

  @override
  bool operator ==(Object other) =>
      other is ChatContact &&
      other.name == name &&
      listEquals(other.phones, phones);

  @override
  int get hashCode => Object.hash(name, Object.hashAll(phones));

  @override
  String toString() => 'ChatContact($name)';
}

/// How a message drawn as a card reads on one line (conversation lists,
/// quotes, notifications), or `null` for an ordinary message.
String? chatCardLabel(String? content) {
  if (ChatLocation.isLocationMessage(content)) {
    return '${ChatLocation.marker} ${ChatLocation.label}';
  }
  final contacts = ChatContact.parse(content);
  return switch (contacts.length) {
    0 => null,
    1 => '${ChatContact.marker} ${contacts.single.displayName}',
    final count => '${ChatContact.marker} $count contacts',
  };
}
