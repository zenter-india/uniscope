import { specializationKey } from './specialization-name';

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

  it('does not merge a degree prefix or a typo — that needs a decision', () => {
    expect(specializationKey('DNB- Cardiology')).not.toBe(
      specializationKey('Cardiology'),
    );
    expect(specializationKey('DM - Geriatic Mental Health')).not.toBe(
      specializationKey('DM - Geriatric Mental Health'),
    );
  });

  it('keeps non-English letters', () => {
    expect(specializationKey('Ayurveda – आयुर्वेद')).toContain('आयुर्वेद');
  });
});
