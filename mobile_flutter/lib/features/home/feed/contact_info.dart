import 'blocked_words.dart';

/// App-side copy of the backend's contact-detail check
/// (backend/src/modules/community/moderation/contact-info.ts). Posts and
/// comments may not carry phone numbers, links, emails, UPI ids, @handles or
/// WhatsApp / Telegram / Snapchat / Discord mentions. This warns while typing;
/// the server check is the one that decides. Keep the two in step.

const kContactAppWords = [
  'whatsapp',
  'whatsap',
  'watsapp',
  'whatapp',
  'whtsapp',
  'telegram',
  'snapchat',
  'discord',
];

final _appMatcher = BlockedWordsMatcher(kContactAppWords);

const _digitBlocks = [0x660, 0x6f0, 0x966, 0xff10];

/// Drops highlight stars and invisible characters and turns digits written in
/// other scripts into 0-9.
String _normalise(String text) {
  final out = StringBuffer();
  for (final cp in text.runes) {
    if (cp == 0x2a || (cp >= 0x200b && cp <= 0x200d) || cp == 0xfeff) continue;
    int? block;
    for (final b in _digitBlocks) {
      if (cp >= b && cp <= b + 9) block = b;
    }
    out.write(block == null ? String.fromCharCode(cp) : '${cp - block}');
  }
  return out.toString();
}

// Phone numbers
const _digitWords = 'zero|oh|one|two|three|four|five|six|seven|eight|nine';
const _token = '(?:\\d|(?<![a-z])(?:$_digitWords)(?![a-z]))';
const _sep = r'[\s.\-()_,/]{0,2}';
final _phoneRun = RegExp(
  '(?<![\\p{L}\\p{N}])\\+?$_token(?:$_sep$_token)+',
  caseSensitive: false,
  unicode: true,
);
final _tokenRe = RegExp(_token, caseSensitive: false, unicode: true);

bool _isPhoneRun(String run) {
  if (RegExp(r'[a-z]', caseSensitive: false).hasMatch(run)) {
    return _tokenRe.allMatches(run).length >= 8;
  }
  var digits = run.replaceAll(RegExp(r'\D'), '');
  if (run.trimLeft().startsWith('+')) {
    return digits.length >= 10 && digits.length <= 15;
  }
  if (digits.length == 12 && digits.startsWith('91')) {
    digits = digits.substring(2);
  } else if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  return RegExp(r'^[6-9]\d{9}$').hasMatch(digits);
}

// Links
const _tldSafe =
    r'com|net|org|info|xyz|app|link|edu|gov|biz|online|site|store|shop|club|ac\.in|co\.in|edu\.in|org\.in|gov\.in';
const _tldShort = 'in|me|co|io|ly|gl|to|tv|us|uk';
const _domainHead =
    r'(?<![\p{L}\p{N}@._%+\-])[a-z0-9][a-z0-9-]{1,}[a-z0-9](?:\.[a-z0-9-]+)*';
const _domainTail = r'(?![\p{L}\p{N}])(?:[/?#][^\s]*)?';

RegExp _re(String p, {bool ci = true}) =>
    RegExp(p, caseSensitive: !ci, unicode: true);

final _linkRegexes = <RegExp>[
  _re(r'(?:https?://|ftp://|www\.)[^\s]+'),
  _re(r'(?<![\p{L}\p{N}])(?:t\.me|wa\.me)(?![\p{L}\p{N}])(?:[/?#][^\s]*)?'),
  _re('$_domainHead\\.(?:$_tldSafe)$_domainTail'),
  // Two-letter endings only count when the whole address is lowercase.
  _re('$_domainHead\\.(?:$_tldShort)$_domainTail', ci: false),
  _re(r'[a-z0-9-]{2,}\s*(?:\(dot\)|\[dot\]|\{dot\})\s*[a-z]{2,}'),
  _re(
    r'(?<![\p{L}\p{N}])[a-z0-9-]{2,}\s+dot\s+(?:com|net|org|info|app|xyz)(?![\p{L}\p{N}])',
  ),
];

// Emails, UPI ids, handles
const _local = r'[\p{L}\p{N}._%+\-]';
final _emailRegexes = <RegExp>[
  _re('(?<!$_local|@)$_local{2,64}@[a-z][a-z0-9.\\-]{1,63}'),
  _re(
    '$_local{2,64}\\s*(?:\\(at\\)|\\[at\\]|\\{at\\})\\s*[a-z][a-z0-9.\\-]{1,63}'
    '(?:\\s*(?:\\(dot\\)|dot)\\s*(?:com|in|net|org|co\\.in))?',
  ),
  _re(
    r'(?<![\p{L}\p{N}])[\p{L}\p{N}._\-]{3,64}\s+at\s+(?:gmail|googlemail|yahoo|ymail|outlook|hotmail|live|icloud|rediffmail|proton(?:mail)?)(?![\p{L}\p{N}])(?:\s*(?:dot|\.)\s*(?:com|in|net|co\.in))?',
  ),
];
final _handle = _re('(?<!$_local|@)@[a-z_][a-z0-9_.]{2,29}(?![\\p{L}\\p{N}])');

final _trailing = RegExp(r'[.,;:!?)\]}]+$');

void _collect(List<RegExp> regexes, String text, List<String> out) {
  for (final re in regexes) {
    for (final m in re.allMatches(text)) {
      final s = m.group(0)!.trim().replaceAll(_trailing, '');
      if (s.isNotEmpty) out.add(s);
    }
  }
}

/// The contact details found in [text] (stars removed). Empty when none.
List<String> findContactInfo(String text) {
  if (text.isEmpty) return const [];
  final t = _normalise(text);
  final hits = <String>[];

  for (final m in _phoneRun.allMatches(t)) {
    final run = m.group(0)!;
    if (_isPhoneRun(run)) hits.add(run.trim());
  }
  _collect(_linkRegexes, t, hits);
  _collect(_emailRegexes, t, hits);
  _collect([_handle], t, hits);
  hits.addAll(_appMatcher.find(t));

  final unique = hits.toSet().toList();
  return unique
      .where(
        (h) =>
            !unique.any((o) => o != h && o.length > h.length && o.contains(h)),
      )
      .toList();
}
