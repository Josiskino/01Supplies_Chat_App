import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import 'chat_link.dart';

/// Inline links only. Web previews must continue to use [ChatLink.extract].
abstract final class ChatMessageLinks {
  // Match email first so even a numeric mailbox stays intact. Never join
  // numbers across a line break or let a match begin in the middle of an ID.
  static final _contact = RegExp(
    r'(?<email>(?<![\w.+-])[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,})'
    r'|(?<![\w#+@.-])(?:'
    // Two complete numbers separated by whitespace are separate targets.
    r'\+?\d{7,15}(?=[ \u00a0\u202f]+\d{7,}\b)'
    r'|(?:\(?\+[ \u00a0\u202f]?|\()?\d'
    r'(?:\)?[ \u00a0\u202f.\-‐‑]?\(?\d){5,16})(?![\w@])',
  );
  static final _notPhone = RegExp(
    r'^(?:\d{1,2}[-.]\d{1,2}[-.]\d{4}|\d{4}[-.]\d{1,2}[-.]\d{1,2}'
    // Prefer the familiar four pairs of digits over an ambiguous IP address.
    r'|(?!\d{2}(?:\.\d{2}){3}$)\d{1,3}(?:\.\d{1,3}){3}|\d+\.\d+)$',
  );
  static final _reference = RegExp(
    r'(?:#|\b(?:commande|order|réf(?:érence)?|ref(?:erence)?|ticket|code|otp|id|cmd)\b\s*(?:n[°ºo])?[. :#-]*)$',
    caseSensitive: false,
  );
  static final _amount = RegExp(
    r'\s*(?:FCFA\b|F\s?CFA\b|XOF\b|EUR\b|USD\b|[€$£])',
    caseSensitive: false,
  );

  static Iterable<ChatLink> inline(
    String text,
    Iterable<ChatLink> webLinks, {
    bool includeEmails = false,
  }) sync* {
    var cursor = 0;
    for (final link in webLinks) {
      yield* _contacts(text, cursor, link.start, includeEmails);
      yield link;
      cursor = link.start + link.label.length;
    }
    yield* _contacts(text, cursor, text.length, includeEmails);
  }

  static Iterable<ChatLink> _contacts(
    String text,
    int start,
    int end,
    bool includeEmails,
  ) sync* {
    if (start == end) return;
    final part = text.substring(start, end);
    for (final match in _contact.allMatches(part)) {
      final label = match[0]!;
      final offset = start + match.start;
      if (match.namedGroup('email') != null) {
        if (includeEmails) {
          yield ChatLink(offset, label, Uri(scheme: 'mailto', path: label));
        }
        continue;
      }
      // Limit the reference check to the few words before this candidate.
      final before = part.substring(
        match.start > 32 ? match.start - 32 : 0,
        match.start,
      );
      if (_notPhone.hasMatch(label) ||
          _reference.hasMatch(before) ||
          _amount.matchAsPrefix(part, match.end) != null) {
        continue;
      }
      final number = _dialNumber(label);
      if (number != null) {
        yield ChatLink(offset, label, Uri(scheme: 'tel', path: number));
      }
    }
  }

  static String? _dialNumber(String label) {
    final digits = label.replaceAll(RegExp(r'\D'), '');
    final international = label.contains('+') || digits.startsWith('00');
    if (!international) {
      // A bare 228 followed by eight digits already includes the country code.
      if (digits.length == 11 && digits.startsWith('228')) return '+$digits';
      // No country inference for national numbers. Only the dialer can use them.
      return digits.length >= 7 && digits.length <= 15 ? digits : null;
    }
    final raw = digits.startsWith('00') ? digits.substring(2) : digits;
    if (raw.startsWith('0') || raw.length > 15) return null;
    try {
      final parsed = PhoneNumber.parse('+$raw');
      return parsed.isValidLength() ? parsed.international : null;
    } on PhoneNumberException {
      return null;
    }
  }
}
