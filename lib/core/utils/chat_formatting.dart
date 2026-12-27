/// The markers WhatsApp and 01 Chat share: *bold*, _italic_, ~struck~.
abstract final class ChatFormatting {
  static final pattern = RegExp(
    r'(?<![\w*~])([*_~])(?!\s)([^\n*_~]+?)(?<!\s)\1(?!\w)',
  );

  /// The text as it reads where it cannot be styled: lists, quotes.
  static String plain(String text) =>
      text.replaceAllMapped(pattern, (match) => match[2]!);
}
