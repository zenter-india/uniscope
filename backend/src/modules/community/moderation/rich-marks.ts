/**
 * The invisible characters the app puts around words that have their own size
 * or are bold (U+E000..U+E00A and U+E010..U+E01A). The whole U+E000..U+E01F
 * block is reserved for them, so a new kind of run needs no change here.
 *
 * They are formatting, not text: they count toward neither the visible length
 * nor the word check, and they must be stripped before any word check, or
 * dropping one into the middle of a word would hide it.
 */
const RICH_MARKS = /[-]/g;

/** Text without the size and bold characters (they split words, so strip them
 * before any word check). */
export const withoutSizeMarks = (text: string): string =>
  text.replace(RICH_MARKS, '');

/** Characters the reader sees (the *highlight* stars and the size and bold
 * characters are formatting). */
export const visibleLength = (text: string): number =>
  withoutSizeMarks(text).replace(/\*/g, '').trim().length;
