import { mixByRole } from './feed-mix';

type P = { id: number; mentor: boolean };
const p = (id: number, mentor: boolean): P => ({ id, mentor });
const ids = (xs: P[]) => xs.map((x) => x.id);

describe('mixByRole', () => {
  it('takes turns, starting with whoever ranked first', () => {
    const ranked = [p(1, true), p(2, true), p(3, true), p(4, false), p(5, false)];
    expect(ids(mixByRole(ranked, (x) => x.mentor))).toEqual([1, 4, 2, 5, 3]);
  });

  it('starts with a student when a student ranked first', () => {
    const ranked = [p(1, false), p(2, true), p(3, true), p(4, true)];
    expect(ids(mixByRole(ranked, (x) => x.mentor))).toEqual([1, 2, 3, 4]);
  });

  it('keeps each side in its own order and drops nothing', () => {
    const ranked = [p(1, true), p(2, false), p(3, false), p(4, false), p(5, true)];
    const out = mixByRole(ranked, (x) => x.mentor);
    expect(ids(out)).toEqual([1, 2, 5, 3, 4]);
    expect(out).toHaveLength(ranked.length);
  });

  it('leaves a one-sided list as it is', () => {
    const ranked = [p(1, true), p(2, true)];
    expect(mixByRole(ranked, (x) => x.mentor)).toBe(ranked);
  });
});
