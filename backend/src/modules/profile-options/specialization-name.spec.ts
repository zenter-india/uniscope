import {
  hasDegreePrefix,
  preferredSpelling,
  specializationKey,
} from './specialization-name';

describe('specializationKey', () => {
  it('ignores capitals, spacing and punctuation', () => {
    expect(specializationKey('  MD  -  Micro-biology ')).toBe(
      specializationKey('md - microbiology'),
    );
  });

  it('treats "&" and "and" as the same word', () => {
    expect(specializationKey('MS - Obstetrics & Gynaecology')).toBe(
      specializationKey('MS - Obstetrics and Gynaecology'),
    );
  });

  it('treats a name with and without its degree prefix as the same', () => {
    const same = (a: string, b: string) =>
      expect(specializationKey(a)).toBe(specializationKey(b));
    same('DNB- Cardiology', 'Cardiology');
    same(
      'DM - Clinical Immunology & Rheumatology',
      'Clinical Immunology & Rheumatology',
    );
    same(
      'MCh - Urology/Genito-Urinary Surgery',
      'Urology/Genito-Urinary Surgery',
    );
    same('Diploma - Anaesthesia', 'Anaesthesia');
  });

  it('does not merge a typo, or a name that only starts like a prefix', () => {
    expect(specializationKey('DM - Geriatic Mental Health')).not.toBe(
      specializationKey('DM - Geriatric Mental Health'),
    );
    // "Ms" here is part of the word, not a prefix.
    expect(specializationKey('Msk Radiology')).not.toBe(
      specializationKey('Radiology'),
    );
  });

  it('keeps non-English letters', () => {
    expect(specializationKey('Ayurveda – आयुर्वेद')).toContain('आयुर्वेद');
  });
});

describe('hasDegreePrefix', () => {
  it('spots the prefixes the lists use', () => {
    for (const name of [
      'DNB- Cardiology',
      'DM - Neurology',
      'MCh - Hand Surgery',
      'MD - Anatomy',
      'MS - Orthopaedics',
    ]) {
      expect(hasDegreePrefix(name)).toBe(true);
    }
    expect(hasDegreePrefix('Cardiology')).toBe(false);
    expect(hasDegreePrefix('Msk Radiology')).toBe(false);
  });
});

describe('preferredSpelling', () => {
  it('prefers the prefixed spelling even when the bare one is more common', () => {
    expect(
      preferredSpelling(
        new Map([
          ['Plastic Surgery', 46],
          ['MCh - Plastic Surgery', 1],
        ]),
      ),
    ).toBe('MCh - Plastic Surgery');
  });

  it('among prefixed (or all bare) spellings, takes the most common, then the alphabetical first', () => {
    expect(
      preferredSpelling(
        new Map([
          ['DM - Cardiology', 135],
          ['MCh - Cardiology', 1],
        ]),
      ),
    ).toBe('DM - Cardiology');
    expect(
      preferredSpelling(
        new Map([
          ['B spelling', 2],
          ['A spelling', 2],
        ]),
      ),
    ).toBe('A spelling');
  });
});
