/**
 * Abusive-word filter for community posts and comments (UNI-41). No AI: a
 * word list plus matching that sees through the usual tricks:
 *
 *   - letter swaps: f0ck, ch0tiya, @ss, $hit (digits and symbols mapped back)
 *   - stretched letters: fuuuuck, shiiit
 *   - masked letters: f*ck, sh*t (one star may stand in for one letter)
 *   - spacing and dots: f u c k, s.h.i.t
 *   - common endings on English words: fucks, fucking, bitches
 *
 * A word only matches on its own, so harmless words that happen to contain
 * a blocked one (class, assess, Scunthorpe) are left alone.
 *
 * The same list is sent to the app (GET /community/blocked-words) so it can
 * warn before posting, but the server check here is the one that counts.
 * To add a word: put it in lowercase in the right group below.
 */

const ENGLISH = [
  'fuck', 'fucker', 'fucking', 'motherfucker', 'fck', 'fuk', 'wtf',
  'shit', 'bullshit', 'shithead',
  'bitch', 'bastard', 'asshole', 'ass', 'arsehole', 'jackass', 'dumbass',
  'dick', 'dickhead', 'cock', 'cunt', 'pussy', 'prick', 'twat', 'wanker',
  'slut', 'whore', 'skank',
  'retard', 'retarded', 'faggot', 'fag', 'nigger', 'nigga', 'tranny',
  'douche', 'douchebag', 'bollocks', 'porn', 'boobs', 'dildo',
];

/** Hindi / Hinglish, written in English letters. */
const HINGLISH = [
  'chutiya', 'chutia', 'chootiya', 'chutiye', 'chut',
  'madarchod', 'maderchod', 'madarjaat',
  'behenchod', 'bhenchod', 'benchod', 'bhenchodd',
  'bhosdike', 'bhosdi', 'bhosda', 'bhosadi',
  'gandu', 'gaandu', 'gaand', 'gand',
  'lund', 'lauda', 'lavda', 'lawda', 'loda', 'lodu',
  'randi', 'randwa',
  'harami', 'haramkhor', 'haraamzaada', 'haramzada',
  'kamina', 'kamine', 'kaminey',
  // Not "chod" on its own: "chod do" (leave it) is everyday Hinglish.
  'chodu', 'chudai', 'jhaatu', 'jhatu', 'jhaant',
  'bhadwa', 'bhadwe', 'bhadve', 'dalla', 'chinal',
  'bakchod', 'bakchodi',
];

/** Hindi in Devanagari. */
const DEVANAGARI = [
  'चूतिया', 'चुतिया', 'मादरचोद', 'बहनचोद', 'भेनचोद', 'भोसडी', 'भोसड़ी',
  'गांडू', 'गांड', 'रंडी', 'हरामी', 'हरामज़ादा', 'लौड़ा', 'लौडा', 'कमीना',
  'भड़वा', 'चोद',
];

/** Tamil and Telugu, written in English letters. */
const SOUTH_INDIAN = [
  'thevidiya', 'thevdiya', 'punda', 'pundai', 'koothi',
  'lanja', 'lanjakodaka', 'dengey', 'modda',
];

export const BLOCKED_WORDS: readonly string[] = [
  ...new Set([...ENGLISH, ...HINGLISH, ...DEVANAGARI, ...SOUTH_INDIAN]),
];

/** Digits and symbols people use in place of letters. */
const LOOKALIKES: Record<string, string> = {
  '0': 'o',
  '1': 'i',
  '3': 'e',
  '4': 'a',
  '5': 's',
  '7': 't',
  '8': 'b',
  '@': 'a',
  $: 's',
  '!': 'i',
  '|': 'i',
};

/** Lowercases and maps lookalikes, one character for one character, so
 * match positions still point at the original text. */
export function normaliseForMatching(text: string): string {
  let out = '';
  for (const ch of text) {
    const lower = ch.toLowerCase();
    const one = lower.length === ch.length ? lower : ch;
    out += LOOKALIKES[one] ?? one;
  }
  return out;
}

const escapeRe = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// Punctuation (but not spaces) may sit between letters: s.h.i.t, f-u-c-k.
const PUNCT_GAP = '[^\\p{L}\\p{M}\\p{N}\\s]*';
// Fully spaced-out words (f u c k) need a gap between every single letter, so
// two ordinary words next to each other ("rand is") never join into one.
const SPACED_GAP = '[^\\p{L}\\p{M}\\p{N}]+';
const WORDISH = '[\\p{L}\\p{M}\\p{N}]';

function patternFor(word: string): string {
  const letters = [...word];
  const compact = letters.map((c) => `(?:${escapeRe(c)}+|\\*)`).join(PUNCT_GAP);
  // English words also catch the usual endings (fucks, bitches, fucked).
  const withEndings = /^[a-z]+$/.test(word)
    ? `${compact}(?:s|es|ed|ing|in|er|ers|z)?`
    : compact;
  if (letters.length < 3) return withEndings;
  const spaced = letters.map((c) => `(?:${escapeRe(c)}|\\*)`).join(SPACED_GAP);
  return `(?:${withEndings}|${spaced})`;
}

/** Builds one matcher for a word list, with all the tricks above. Longest
 * words first, so "motherfucker" wins over "fucker". */
export function compileWordMatcher(words: readonly string[]): RegExp {
  return new RegExp(
    `(?<!${WORDISH})(?:${[...words]
      .sort((a, b) => b.length - a.length)
      .map(patternFor)
      .join('|')})(?!${WORDISH})`,
    'giu',
  );
}

/** `*word*` is the app's highlight, not masked letters. Its two stars are
 * swapped for spaces (same length, so match positions still point at the
 * original text); left in, "*all*" read as `*`, `a`, `l`, `l`, `*` and matched
 * "dalla". A lone star inside a word (f*ck) is not a pair and still masks. */
export function blankHighlightMarks(text: string): string {
  return text.replace(/\*([^*\n]+)\*/g, (_, inner: string) => ` ${inner} `);
}

/** The matches of [matcher] in [text], as they were written. */
export function findWithMatcher(matcher: RegExp, text: string): string[] {
  if (!text) return [];
  const normalised = normaliseForMatching(blankHighlightMarks(text));
  const found = new Set<string>();
  for (const m of normalised.matchAll(matcher)) {
    const original = text.slice(m.index, m.index + m[0].length).trim();
    if (original) found.add(original);
  }
  return [...found];
}

const MATCHER = compileWordMatcher(BLOCKED_WORDS);

/** The blocked words found in [text], as they were written (so the app can
 * highlight them). Empty when the text is clean. */
export function findBlockedWords(text: string): string[] {
  return findWithMatcher(MATCHER, text);
}
