/**
 * UNI-43 — only PG mentors earn the referral reward.
 *
 * A mentor's degree is `UserProfile.qualification` (the pick from the degree
 * list in the sign-up steps, or the text they typed under "Others"), and the
 * field of study is `UserProfile.stream`. The reward is decided when the
 * invited mentor is verified, because that is when the degree is final.
 *
 * What counts as PG is kept in this one place so it is easy to change.
 *  - PG: "PG", "MD/MS", "DNB", "DM/MCh", "MDS", "M.Tech/M.E".
 *  - "Doctorate" counts as PG (it needs a PG degree first).
 *  - "Diploma" counts only for the Medical stream (a PG diploma there);
 *    an Engineering diploma is an undergraduate course.
 *  - UG degrees ("MBBS", "BDS", "B.Tech/B.E", "UG"), "Others" and anything
 *    typed by hand do not count.
 *  - No degree on file at all is "unknown": we don't decide anything.
 */
const PG_DEGREES = new Set([
  'pg',
  'md/ms',
  'dnb',
  'dm/mch',
  'mds',
  'm.tech/m.e',
  'doctorate',
]);

export type MentorLevel = 'PG' | 'NOT_PG' | 'UNKNOWN';

const clean = (v: string | null | undefined) =>
  (v ?? '').trim().replace(/\s+/g, ' ').toLowerCase();

export function mentorLevel(
  stream: string | null | undefined,
  degree: string | null | undefined,
): MentorLevel {
  const d = clean(degree);
  if (!d) return 'UNKNOWN';
  if (PG_DEGREES.has(d)) return 'PG';
  if (d === 'diploma' && clean(stream) === 'medical') return 'PG';
  return 'NOT_PG';
}
