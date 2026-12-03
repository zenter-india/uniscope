import {
  CUSTOM_DEGREE_QUEUE_STREAM,
  CUSTOM_DEGREE_STREAMS,
} from '../profile-options/custom-degree-streams.js';
import { DEGREE_NAME_PATTERN } from '../profile-options/dto/submit-custom-degree.dto.js';

/**
 * What the public website form sends when someone types their own course or
 * specialization. The form submits the typed text in the same field as a
 * picked one (`degree` / `qualification` / `specialization`), so the backend
 * has to recognise "this is not one of the built-in choices" itself, then queue
 * it for admin approval the same way the mobile app does.
 */

/** The built-in degree choices per stream — mirrors `DEGREES`,
 * `DEGREES_BY_STREAM` and `DEFAULT_NON_MEDICAL_DEGREES` in `web/lib/options.ts`
 * (and mobile `degreesForStream`). Kept in sync by hand, like the other
 * web-mirroring constants in this module: a value missing here is queued for an
 * admin as if the person had typed it, which is harmless but noisy. */
const STANDARD_DEGREES_BY_STREAM: Record<string, readonly string[]> = {
  Medical: [
    'MBBS',
    'PG',
    'MD/MS',
    'DNB',
    'Diploma',
    'Doctorate',
    'DM/MCh',
    'Others',
  ],
  Dental: ['BDS', 'MDS', 'Doctorate', 'Others'],
  Engineering: ['B.Tech/B.E', 'M.Tech/M.E', 'Diploma', 'Doctorate', 'Others'],
};
const DEFAULT_DEGREES = ['UG', 'PG', 'Doctorate', 'Others'] as const;

/** Offered first on the aspirant form's qualification list, in every stream. */
const ALWAYS_STANDARD = ['Higher Secondary (12th)'] as const;

/** The built-in degree choices for a stream, without the catch-all "Others". */
export function builtInDegrees(stream: string): string[] {
  return [
    ...(STANDARD_DEGREES_BY_STREAM[stream] ?? DEFAULT_DEGREES),
    ...ALWAYS_STANDARD,
  ].filter((d) => d.toLowerCase() !== 'others');
}

/** Collapses whitespace like the approval services do, so "B.  Pharm" and
 * "b.pharm" are one entry. */
export function tidyTypedName(raw: string): string {
  return raw.trim().replace(/\s+/g, ' ');
}

/** The typed course, ready to queue — or null when it is a built-in choice,
 * the catch-all "Others", or an empty/odd value.
 *
 * When the person typed their own stream (not one of the app's), the course is
 * parked under stream "Others" with the typed stream as a hint, and an admin
 * picks the real stream before it is shown to anyone. */
export function customDegreeToQueue(
  stream: string | undefined,
  rawDegree: string | undefined,
): { stream: string; name: string; requestedStream?: string } | null {
  if (!stream || !rawDegree) return null;
  const name = tidyTypedName(rawDegree);
  if (name.length < 2 || name.length > 50) return null;
  if (!DEGREE_NAME_PATTERN.test(name)) return null;
  const key = name.toLowerCase();
  if (key === 'other' || key === 'others') return null;
  const builtIn = [
    ...(STANDARD_DEGREES_BY_STREAM[stream] ?? DEFAULT_DEGREES),
    ...ALWAYS_STANDARD,
  ];
  if (builtIn.some((d) => d.toLowerCase() === key)) return null;
  if (CUSTOM_DEGREE_STREAMS.includes(stream)) return { stream, name };

  const typedStream = tidyTypedName(stream);
  const keepHint =
    typedStream.length >= 2 &&
    typedStream.length <= 60 &&
    DEGREE_NAME_PATTERN.test(typedStream) &&
    typedStream.toLowerCase() !== 'others';
  return {
    stream: CUSTOM_DEGREE_QUEUE_STREAM,
    name,
    ...(keepHint && { requestedStream: typedStream }),
  };
}

/** A typed specialization worth sending to an admin for the mentor's college:
 * a plausible name. Whether it is already on the college's list is checked by
 * the approval service itself (it answers `ALREADY_LISTED`). */
export function specializationToQueue(
  rawSpecialization: string | undefined,
): string | null {
  if (!rawSpecialization) return null;
  const name = tidyTypedName(rawSpecialization);
  if (name.length < 2 || name.length > 100) return null;
  if (!DEGREE_NAME_PATTERN.test(name)) return null;
  const key = name.toLowerCase();
  if (key === 'other' || key === 'others') return null;
  return name;
}
