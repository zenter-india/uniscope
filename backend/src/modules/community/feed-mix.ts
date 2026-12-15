/**
 * Mixes a ranked list so students' and mentors' posts take turns, instead of
 * one side filling the feed. Each side keeps its own order; the first post is
 * whichever side ranked highest, and once one side runs out the rest of the
 * other follows.
 */
export function mixByRole<T>(ranked: T[], isMentor: (item: T) => boolean): T[] {
  const mentors = ranked.filter(isMentor);
  const others = ranked.filter((r) => !isMentor(r));
  if (mentors.length === 0 || others.length === 0) return ranked;
  const out: T[] = [];
  let takeMentor = isMentor(ranked[0]);
  let m = 0;
  let o = 0;
  while (m < mentors.length || o < others.length) {
    if (takeMentor && m < mentors.length) out.push(mentors[m++]);
    else if (!takeMentor && o < others.length) out.push(others[o++]);
    else if (m < mentors.length) out.push(mentors[m++]);
    else out.push(others[o++]);
    takeMentor = !takeMentor;
  }
  return out;
}
