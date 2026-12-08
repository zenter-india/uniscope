/**
 * One key for "the same specialization, written differently", so a variant
 * can't be added as a second entry. Ignored: capitals, spacing, punctuation,
 * "&" versus "and", and a leading degree prefix ("DNB- Cardiology" and
 * "Cardiology" are the same specialization).
 *
 * Typos are NOT matched ("Geriatic" vs "Geriatric") — only a person can tell
 * those are the same.
 */

/** "MD - ", "DM - ", "MCh - ", "DNB- " … at the start of a name. */
const DEGREE_PREFIX =
  /^(md|ms|dm|mch|dnb|dipnb|diploma|pg diploma|pgd)\s*-\s*/i;

/** Whether the name starts with a degree prefix ("DNB- Cardiology"). */
export function hasDegreePrefix(name: string): boolean {
  return DEGREE_PREFIX.test(name.trim());
}

export function specializationKey(name: string): string {
  return name
    .trim()
    .toLowerCase()
    .replace(DEGREE_PREFIX, '')
    .replace(/&/g, 'and')
    .replace(/[^\p{L}\p{M}\p{N}]/gu, '');
}

/**
 * Which spelling to show when one specialization is written several ways:
 * the prefixed one wins (product decision), then the one most colleges use,
 * then the alphabetically first so the choice is stable.
 */
export function preferredSpelling(counts: Map<string, number>): string {
  return [...counts.entries()].sort(
    (a, b) =>
      Number(hasDegreePrefix(b[0])) - Number(hasDegreePrefix(a[0])) ||
      b[1] - a[1] ||
      a[0].localeCompare(b[0]),
  )[0][0];
}
