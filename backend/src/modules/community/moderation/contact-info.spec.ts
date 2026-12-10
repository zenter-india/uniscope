import { findContactInfo, normaliseForContacts } from './contact-info';

describe('findContactInfo', () => {
  it('passes ordinary posts and comments', () => {
    for (const ok of [
      'Visit the hostel before you decide.',
      'I scored 650 in NEET and got a government seat.',
      'The fee is 1,20,000 a year, hostel extra.',
      'Batches of 2023 2024 2025 all had the same cutoff.',
      'We were 120 students in 2 sections, around 60 each.',
      'Call it at 9 pm, then meet me at college.',
      'Ph.D after B.Tech is common. e.g. IIT students.',
      'Doing B.Com and M.Com, then CA. Also B.Sc Nursing.',
      'Joined AIIMS.In the first year it was tough.',
      'Cutoff was 99.5 percentile in round 1, 98.7 in round 2.',
      'Mess food is fine @ 3pm, hostel is far.',
      'Anyone someone else knows? one two three, that is all.',
      'Whats up everyone, how is the campus?',
    ]) {
      expect(findContactInfo(ok)).toEqual([]);
    }
  });

  it('catches phone numbers however they are written', () => {
    expect(findContactInfo('call 9876543210 now')).toEqual(['9876543210']);
    expect(findContactInfo('+91 98765 43210')).toEqual(['+91 98765 43210']);
    expect(findContactInfo('098765-43210')).toEqual(['098765-43210']);
    expect(findContactInfo('9 8 7 6 5 4 3 2 1 0')).toEqual(['9 8 7 6 5 4 3 2 1 0']);
    expect(findContactInfo('(987) 654.3210')).toHaveLength(1);
    expect(findContactInfo('*98765* *43210*')).toEqual(['98765 43210']);
    expect(findContactInfo('९८७६५४३२१०')).toEqual(['9876543210']);
  });

  it('catches spelled-out numbers', () => {
    expect(findContactInfo('nine eight seven six five four three two one zero')).toHaveLength(1);
    expect(findContactInfo('98765 four three two one')).toHaveLength(1);
  });

  it('catches links', () => {
    expect(findContactInfo('see https://example.com/join?x=1')).toEqual([
      'https://example.com/join?x=1',
    ]);
    expect(findContactInfo('www.mysite.in')).toEqual(['www.mysite.in']);
    expect(findContactInfo('join t.me/uniscopegroup')).toEqual(['t.me/uniscopegroup']);
    expect(findContactInfo('bit.ly/abc123')).toEqual(['bit.ly/abc123']);
    expect(findContactInfo('mysite.com')).toEqual(['mysite.com']);
    expect(findContactInfo('mysite dot com')).toEqual(['mysite dot com']);
    expect(findContactInfo('mysite (dot) in')).toEqual(['mysite (dot) in']);
    expect(findContactInfo('http://exa*mple.com')).toEqual(['http://example.com']);
  });

  it('catches emails and UPI ids', () => {
    expect(findContactInfo('mail me at rahul.k@gmail.com')).toEqual(['rahul.k@gmail.com']);
    expect(findContactInfo('pay rahul@okaxis')).toEqual(['rahul@okaxis']);
    expect(findContactInfo('9876543210@ybl')).toEqual(['9876543210@ybl']);
    expect(findContactInfo('rahul (at) gmail dot com')).toHaveLength(1);
    expect(findContactInfo('rahul at gmail dot com')).toHaveLength(1);
  });

  it('catches @handles', () => {
    expect(findContactInfo('follow @rahul_k for more')).toEqual(['@rahul_k']);
    expect(findContactInfo('dm @ra.hul.')).toEqual(['@ra.hul']);
  });

  it('catches WhatsApp, Telegram, Snapchat and Discord mentions', () => {
    expect(findContactInfo('ping me on WhatsApp')).toEqual(['WhatsApp']);
    expect(findContactInfo('w h a t s a p p me')).toEqual(['w h a t s a p p']);
    expect(findContactInfo('wh@tsapp')).toEqual(['wh@tsapp']);
    expect(findContactInfo('join our Telegram group')).toEqual(['Telegram']);
    expect(findContactInfo('add me on snapchat')).toEqual(['snapchat']);
    expect(findContactInfo('discord server link')).toEqual(['discord']);
  });

  it('returns each thing once, without its pieces', () => {
    expect(findContactInfo('me@gmail.com me@gmail.com')).toEqual(['me@gmail.com']);
  });
});

describe('normaliseForContacts', () => {
  it('removes stars and invisible characters', () => {
    expect(normaliseForContacts('9*8​7')).toBe('987');
  });
});
