import { findBlockedWords, normaliseForMatching } from './blocked-words';

describe('findBlockedWords', () => {
  it('passes clean text', () => {
    expect(findBlockedWords('Visit the hostel before you decide.')).toEqual([]);
  });

  it('does not flag harmless words that contain a blocked one', () => {
    for (const ok of [
      'This class is great',
      'Assess the college first',
      'I passed my exams',
      'Scunthorpe',
      'Hitchcock movies',
      'Grand campus',
      'My cocktail',
      'as soon as possible',
      'chod do yaar, next round try karo',
      'Sunni and Shia students both welcome',
      'The rand is a currency',
    ]) {
      expect(findBlockedWords(ok)).toEqual([]);
    }
  });

  it('catches plain English and Hinglish abuse', () => {
    expect(findBlockedWords('what the fuck')).toEqual(['fuck']);
    expect(findBlockedWords('tu chutiya hai')).toEqual(['chutiya']);
    expect(findBlockedWords('Madarchod')).toEqual(['Madarchod']);
  });

  it('sees through common tricks', () => {
    expect(findBlockedWords('f*ck this')).toEqual(['f*ck']);
    expect(findBlockedWords('fuuuuuck')).toEqual(['fuuuuuck']);
    expect(findBlockedWords('ch0tiya')).toEqual([]); // o is not u: not the word
    expect(findBlockedWords('chut1ya')).toEqual(['chut1ya']);
    expect(findBlockedWords('$hit')).toEqual(['$hit']);
    expect(findBlockedWords('f u c k')).toEqual(['f u c k']);
    expect(findBlockedWords('s.h.i.t')).toEqual(['s.h.i.t']);
    expect(findBlockedWords('BITCHES everywhere')).toEqual(['BITCHES']);
  });

  it('catches Devanagari', () => {
    expect(findBlockedWords('तू चूतिया है')).toEqual(['चूतिया']);
  });

  it('finds words inside highlight stars', () => {
    expect(findBlockedWords('this is *bullshit*')).toEqual(['bullshit']);
  });

  it('does not read the *highlight* stars as masked letters', () => {
    // "*all*" used to match dalla (the two stars standing in for d and a).
    for (const ok of [
      'we *all* want this',
      '*all*',
      '*also I have left some space so that we*',
      '*all* *and* *any*',
    ]) {
      expect(findBlockedWords(ok)).toEqual([]);
    }
  });

  it('still catches masked words and abuse inside a highlight', () => {
    expect(findBlockedWords('what the f*ck')).toEqual(['f*ck']);
    expect(findBlockedWords('you are a *bitch* today')).toEqual(['bitch']);
  });

  it('returns each word once', () => {
    expect(findBlockedWords('shit shit shit')).toEqual(['shit']);
  });
});

describe('normaliseForMatching', () => {
  it('keeps the same length so positions line up', () => {
    const s = 'F0ck $h1T @ss';
    expect(normaliseForMatching(s)).toHaveLength(s.length);
    expect(normaliseForMatching(s)).toBe('fock shit ass');
  });
});
