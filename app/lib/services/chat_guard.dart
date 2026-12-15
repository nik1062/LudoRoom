/// Client-side copy of the server's chat rules.
///
/// The server is authoritative and re-checks everything; this guard exists so
/// the player gets instant feedback instead of a round trip. Keep the two files
/// in sync (`server/security.js` → `sanitizeChat`).
class ChatGuard {
  const ChatGuard._();

  static const int maxLength = 200;

  static final RegExp _link = RegExp(r'(https?://|www\.)\S+', caseSensitive: false);
  static final RegExp _html = RegExp(r'<[^>]*>');
  static final RegExp _phone = RegExp(r'(?:\+?\d[\s().-]?){10,}');
  static final RegExp _otp = RegExp(
    r'\b(otp|one[\s-]?time\s?(password|code)|verification\s+code)\b',
    caseSensitive: false,
  );
  static final List<RegExp> _spam = <RegExp>[
    RegExp(r'\bfree\s+(coins?|money|cash|robux)\b', caseSensitive: false),
    RegExp(r'\bclick\s+here\b', caseSensitive: false),
    RegExp(r'\bsubscribe\b', caseSensitive: false),
    RegExp(r'\bpromo\s+code\b', caseSensitive: false),
    RegExp(r'\btelegram\b', caseSensitive: false),
    RegExp(r'\bwhats\s?app\s+me\b', caseSensitive: false),
  ];

  /// Returns a human error, or `null` when the message may be sent.
  static String? validate(String raw) {
    final String text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) return 'Message is empty.';
    if (text.length > maxLength) {
      return 'Keep messages under $maxLength characters.';
    }
    if (_link.hasMatch(text)) return 'Links are not allowed in chat.';
    if (_html.hasMatch(text)) return 'HTML is not allowed in chat.';
    if (_phone.hasMatch(text)) return 'Do not share phone numbers in chat.';
    if (_otp.hasMatch(text)) return 'Never share OTPs or codes in chat.';
    for (final RegExp pattern in _spam) {
      if (pattern.hasMatch(text)) {
        return 'That looks like spam, try something else.';
      }
    }
    return null;
  }

  /// Normalises a message the same way the server does.
  static String clean(String raw) => raw.replaceAll(RegExp(r'\s+'), ' ').trim();
}
