/**
 * Joins specialization lists (the built-in one and the ones from the college
 * data) into one dropdown list without showing the same specialization twice.
 *
 * The college data spells most DM/MCh and DNB specializations with their
 * degree prefix ("DNB- Cardiology"), while the built-in list has the bare name
 * ("Cardiology"). The prefixed spelling is the one we keep, so a bare name is
 * dropped whenever its prefixed form is in the list. Same keys as the
 * backend's `specializationKey` (capitals, spacing, punctuation, "&" vs "and").
 *
 * Different prefixes are kept apart ("DM - Cardiology" and "DNB- Cardiology"
 * are different qualifications), and typos are not matched.
 */

/** "MD - ", "DM - ", "MCh - ", "DNB- " ... at the start of a name. */
const DEGREE_PREFIX = /^(md|ms|dm|mch|dnb|dipnb|diploma|pg diploma|pgd)\s*-\s*/i;

export function hasDegreePrefix(name: string): boolean {
  return DEGREE_PREFIX.test(name.trim());
}

export function specializationKey(name: string): string {
  return name
    .trim()
    .toLowerCase()
    .replace(DEGREE_PREFIX, "")
    .replace(/&/g, "and")
    .replace(/[^\p{L}\p{M}\p{N}]/gu, "");
}

/** The lists joined, A-Z, each specialization once (prefixed spelling wins). */
export function mergeSpecializations(...lists: readonly string[][]): string[] {
  const all = Array.from(new Set(lists.flat()));
  const prefixedKeys = new Set(all.filter(hasDegreePrefix).map(specializationKey));
  return all
    .filter((name) => hasDegreePrefix(name) || !prefixedKeys.has(specializationKey(name)))
    .sort();
}
