/**
 * Contact-detail filter for community posts and comments (UNI-41).
 *
 * The feed is for sharing what you know, not for taking people off the app.
 * Posts and comments may not carry:
 *
 *   - phone numbers (+91 98765 43210, 9 8 7 6 5..., "nine eight seven...")
 *   - links (https://..., www.x.com, bit.ly/abc, "site dot com")
 *   - email addresses and UPI ids (name@gmail.com, name@okaxis, "name at gmail")
 *   - @handles (@someone)
 *   - WhatsApp / Telegram / Snapchat / Discord mentions
 *
 * Highlight stars (*like this*) and invisible characters are removed before
 * checking, so they can't be used to break a number or link apart.
 *
 * The same rules live in the app (features/home/feed/contact_info.dart) to warn
 * while typing; this server check is the one that counts. Keep the two in step.
 */

import { compileWordMatcher, findWithMatcher } from './blocked-words.js';

/** Apps people use to move a conversation elsewhere. */
export const CONTACT_APP_WORDS: readonly string[] = [
  'whatsapp', 'whatsap', 'watsapp', 'whatapp', 'whtsapp',
  'telegram', 'snapchat', 'discord',
];

const APP_MATCHER = compileWordMatcher(CONTACT_APP_WORDS);

/** Starting code points of digit blocks that are not plain 0-9. */
const DIGIT_BLOCKS = [0x660, 0x6f0, 0x966, 0xff10];

/** Drops highlight stars and invisible characters and turns digits written in
 * other scripts (९८७, ９８７) into 0-9. */
export function normaliseForContacts(text: string): string {
  let out = '';
  for (const ch of text) {
    const cp = ch.codePointAt(0)!;
    if (ch === '*' || (cp >= 0x200b && cp <= 0x200d) || cp === 0xfeff) continue;
    const block = DIGIT_BLOCKS.find((b) => cp >= b && cp <= b + 9);
    out += block === undefined ? ch : String(cp - block);
  }
  return out;
}

// ── phone numbers ────────────────────────────────────────────────────────────

const DIGIT_WORDS = 'zero|oh|one|two|three|four|five|six|seven|eight|nine';
const TOKEN = `(?:\\d|(?<![a-z])(?:${DIGIT_WORDS})(?![a-z]))`;
const SEP = '[\\s.\\-()_,/]{0,2}';
const PHONE_RUN = new RegExp(
  `(?<![\\p{L}\\p{N}])\\+?${TOKEN}(?:${SEP}${TOKEN})+`,
  'giu',
);
const TOKEN_RE = new RegExp(TOKEN, 'giu');

function isPhoneRun(run: string): boolean {
  if (/[a-z]/i.test(run)) {
    // Digits spelled out, alone or mixed with figures: eight or more of them.
    return (run.match(TOKEN_RE)?.length ?? 0) >= 8;
  }
  let digits = run.replace(/\D/g, '');
  if (run.trimStart().startsWith('+')) {
    return digits.length >= 10 && digits.length <= 15;
  }
  if (digits.length === 12 && digits.startsWith('91')) digits = digits.slice(2);
  else if (digits.length === 11 && digits.startsWith('0')) digits = digits.slice(1);
  // An Indian mobile number. Runs of years ("2023 2024 2025") don't fit.
  return /^[6-9]\d{9}$/.test(digits);
}

// ── links ────────────────────────────────────────────────────────────────────

const TLD_SAFE =
  'com|net|org|info|xyz|app|link|edu|gov|biz|online|site|store|shop|club|ac\\.in|co\\.in|edu\\.in|org\\.in|gov\\.in';
// Two-letter endings are also ordinary sentence ends ("...AIIMS.In the..."),
// so they only count when the whole address is lowercase.
const TLD_SHORT = 'in|me|co|io|ly|gl|to|tv|us|uk';
// The name must be at least 3 characters, so degrees like B.Com, M.Com and
// B.Tech are not mistaken for addresses.
const DOMAIN_HEAD =
  '(?<![\\p{L}\\p{N}@._%+\\-])[a-z0-9][a-z0-9-]{1,}[a-z0-9](?:\\.[a-z0-9-]+)*';
const DOMAIN_TAIL = '(?![\\p{L}\\p{N}])(?:[/?#][^\\s]*)?';

const LINK_REGEXES: RegExp[] = [
  /(?:https?:\/\/|ftp:\/\/|www\.)[^\s]+/giu,
  // Short invite hosts whose name is under 3 characters
  /(?<![\p{L}\p{N}])(?:t\.me|wa\.me)(?![\p{L}\p{N}])(?:[/?#][^\s]*)?/giu,
  new RegExp(`${DOMAIN_HEAD}\\.(?:${TLD_SAFE})${DOMAIN_TAIL}`, 'giu'),
  new RegExp(`${DOMAIN_HEAD}\\.(?:${TLD_SHORT})${DOMAIN_TAIL}`, 'gu'),
  // "site (dot) in", "site [dot] com"
  /[a-z0-9-]{2,}\s*(?:\(dot\)|\[dot\]|\{dot\})\s*[a-z]{2,}/giu,
  // "site dot com": only the endings that are unmistakably addresses
  /(?<![\p{L}\p{N}])[a-z0-9-]{2,}\s+dot\s+(?:com|net|org|info|app|xyz)(?![\p{L}\p{N}])/giu,
];

// ── emails, UPI ids, handles ─────────────────────────────────────────────────

const LOCAL = '[\\p{L}\\p{N}._%+\\-]';
const EMAIL_REGEXES: RegExp[] = [
  // name@gmail.com, name@okaxis (UPI)
  new RegExp(
    `(?<!${LOCAL}|@)${LOCAL}{2,64}@[a-z][a-z0-9.\\-]{1,63}`,
    'giu',
  ),
  // name (at) gmail, name [at] gmail dot com
  new RegExp(
    `${LOCAL}{2,64}\\s*(?:\\(at\\)|\\[at\\]|\\{at\\})\\s*[a-z][a-z0-9.\\-]{1,63}(?:\\s*(?:\\(dot\\)|dot)\\s*(?:com|in|net|org|co\\.in))?`,
    'giu',
  ),
  // name at gmail dot com: only well-known mail providers, so "meet me at
  // college" is fine
  /(?<![\p{L}\p{N}])[\p{L}\p{N}._\-]{3,64}\s+at\s+(?:gmail|googlemail|yahoo|ymail|outlook|hotmail|live|icloud|rediffmail|proton(?:mail)?)(?![\p{L}\p{N}])(?:\s*(?:dot|\.)\s*(?:com|in|net|co\.in))?/giu,
];
const HANDLE = new RegExp(
  `(?<!${LOCAL}|@)@[a-z_][a-z0-9_.]{2,29}(?![\\p{L}\\p{N}])`,
  'giu',
);

function collect(regexes: RegExp[], text: string, out: string[]): void {
  for (const re of regexes) {
    for (const m of text.matchAll(re)) {
      const s = m[0].trim().replace(/[.,;:!?)\]}]+$/, '');
      if (s) out.push(s);
    }
  }
}

/** The contact details found in [text], as written (stars removed). Empty
 * when the text has none. */
export function findContactInfo(text: string): string[] {
  if (!text) return [];
  const t = normaliseForContacts(text);
  const hits: string[] = [];

  for (const m of t.matchAll(PHONE_RUN)) {
    if (isPhoneRun(m[0])) hits.push(m[0].trim());
  }
  collect(LINK_REGEXES, t, hits);
  collect(EMAIL_REGEXES, t, hits);
  collect([HANDLE], t, hits);
  hits.push(...findWithMatcher(APP_MATCHER, t));

  // Keep each thing once, and drop pieces of a longer hit (the "gmail.com" in
  // "me@gmail.com").
  const unique = [...new Set(hits)];
  return unique.filter(
    (h) => !unique.some((o) => o !== h && o.length > h.length && o.includes(h)),
  );
}
