/// App-side copy of the backend's abusive-word check
/// (backend/src/modules/community/moderation/blocked-words.ts). The word list
/// itself comes from the server (GET /community/blocked-words), so it only
/// lives in one place; this file only has the matching rules, kept in step
/// with the backend's. It warns while typing; the server check is the one
/// that decides.
class BlockedWordsMatcher {
  BlockedWordsMatcher(List<String> words) : _re = _build(words);

  final RegExp? _re;

  static const _lookalikes = {
    '0': 'o',
    '1': 'i',
    '3': 'e',
    '4': 'a',
    '5': 's',
    '7': 't',
    '8': 'b',
    '@': 'a',
    r'$': 's',
    '!': 'i',
    '|': 'i',
  };

  static const _punctGap = r'[^\p{L}\p{M}\p{N}\s]*';
  static const _spacedGap = r'[^\p{L}\p{M}\p{N}]+';
  static const _wordish = r'[\p{L}\p{M}\p{N}]';

  static String _pattern(String word) {
    final letters = word.runes.map(String.fromCharCode).toList();
    final compact = letters
        .map((c) => '(?:${RegExp.escape(c)}+|\\*)')
        .join(_punctGap);
    final withEndings = RegExp(r'^[a-z]+$').hasMatch(word)
        ? '$compact(?:s|es|ed|ing|in|er|ers|z)?'
        : compact;
    if (letters.length < 3) return withEndings;
    final spaced = letters
        .map((c) => '(?:${RegExp.escape(c)}|\\*)')
        .join(_spacedGap);
    return '(?:$withEndings|$spaced)';
  }

  static RegExp? _build(List<String> words) {
    if (words.isEmpty) return null;
    final sorted = [...words]..sort((a, b) => b.length.compareTo(a.length));
    return RegExp(
      '(?<!$_wordish)(?:${sorted.map(_pattern).join('|')})(?!$_wordish)',
      caseSensitive: false,
      unicode: true,
    );
  }

  /// Lowercases and swaps lookalikes one character for one character, so
  /// match positions still point at the original text.
  static String _normalise(String text) {
    final out = StringBuffer();
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      final lower = ch.toLowerCase();
      final one = lower.length == ch.length ? lower : ch;
      out.write(_lookalikes[one] ?? one);
    }
    return out.toString();
  }

  /// The blocked words in [text], as written. Empty when the text is clean.
  List<String> find(String text) {
    final re = _re;
    if (re == null || text.isEmpty) return const [];
    final found = <String>{};
    // `*word*` is the highlight, not masked letters: swap its two stars for
    // spaces (same length) so "*all*" is not read as "dalla". Same as the
    // backend's blankHighlightMarks.
    final plain = text.replaceAllMapped(
      RegExp(r'\*([^*\n]+)\*'),
      (m) => ' ${m[1]} ',
    );
    for (final m in re.allMatches(_normalise(plain))) {
      final original = text.substring(m.start, m.end).trim();
      if (original.isNotEmpty) found.add(original);
    }
    return found.toList();
  }
}
