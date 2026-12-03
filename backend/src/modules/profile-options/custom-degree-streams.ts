/** The app's fixed streams (mobile `kStreamOptions` minus the free-typed
 * "Others"). A custom degree always belongs to one of these. */
export const CUSTOM_DEGREE_STREAMS = [
  'Medical',
  'Dental',
  'Engineering',
  'Arts & Humanities',
  'Commerce & Business',
  'Law',
  'Design',
];

/** Where a course typed under a stream the person typed themselves ("Others")
 * is parked until an admin picks the real stream for it. Never a real stream:
 * an entry here can't be approved, and never shows in any stream's course list. */
export const CUSTOM_DEGREE_QUEUE_STREAM = 'Others';

/** Streams a course may be submitted under: the app's own, or the parking one. */
export const CUSTOM_DEGREE_SUBMIT_STREAMS = [
  ...CUSTOM_DEGREE_STREAMS,
  CUSTOM_DEGREE_QUEUE_STREAM,
];
