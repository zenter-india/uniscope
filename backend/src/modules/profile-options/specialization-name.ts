/**
 * One key for "the same specialization, written differently", so a spelling
 * variant can't be added as a second entry: capitals, spacing, punctuation and
 * "&" versus "and" are ignored ("MS - Obstetrics & Gynaecology" and
 * "MS - Obstetrics and Gynaecology" give the same key).
 *
 * It deliberately does NOT strip a degree prefix ("DNB- Cardiology" vs
 * "Cardiology") or fix typos — those need a decision about which name to keep.
 */
export function specializationKey(name: string): string {
  return name
    .toLowerCase()
    .replace(/&/g, 'and')
    .replace(/[^\p{L}\p{M}\p{N}]/gu, '');
}
