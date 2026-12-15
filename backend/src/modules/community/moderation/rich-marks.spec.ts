import { visibleLength, withoutSizeMarks } from './rich-marks';

// What the app writes: U+E000 + level opens a size run, U+E010 + level a bold
// run at that size, U+E01A a bold run at the normal size, U+E00A closes one.
const sizeOpen = (level: number) => String.fromCharCode(0xe000 + level);
const boldOpen = (level: number) => String.fromCharCode(0xe010 + level);
const boldPlain = String.fromCharCode(0xe01a);
const close = String.fromCharCode(0xe00a);

describe('withoutSizeMarks', () => {
  it('removes size runs', () => {
    expect(withoutSizeMarks(`a ${sizeOpen(9)}big${close} word`)).toBe('a big word');
  });

  it('removes bold runs, with and without a size', () => {
    expect(withoutSizeMarks(`a ${boldPlain}bold${close} ${boldOpen(6)}huge${close}`)).toBe(
      'a bold huge',
    );
  });

  it('puts a word back together when a marker was dropped into it', () => {
    // Otherwise a blocked word could be hidden by splitting it with a marker.
    expect(withoutSizeMarks(`ba${boldPlain}dwo${close}rd`)).toBe('badword');
    expect(withoutSizeMarks(`ba${boldOpen(0)}dwo${close}rd`)).toBe('badword');
  });

  it('leaves ordinary text, including the highlight stars, alone', () => {
    expect(withoutSizeMarks('plain *text* here')).toBe('plain *text* here');
  });
});

describe('visibleLength', () => {
  it('counts neither stars nor bold or size characters', () => {
    expect(visibleLength(`*hi* ${boldPlain}there${close} ${sizeOpen(3)}you${close}`)).toBe(
      'hi there you'.length,
    );
  });

  it('is 0 for formatting characters alone', () => {
    expect(visibleLength(`${boldPlain}${close}  ${sizeOpen(2)}${close}`)).toBe(0);
  });
});
