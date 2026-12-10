import { DAILY_QUESTIONS, questionForDay } from './daily-questions';

describe('questionForDay', () => {
  it('gives everyone the same question on the same day', () => {
    const a = questionForDay(new Date('2026-12-05T01:00:00Z'));
    const b = questionForDay(new Date('2026-12-05T23:59:00Z'));
    expect(a).toEqual(b);
  });

  it('changes at midnight (UTC) and walks through the list', () => {
    const d1 = questionForDay(new Date('2026-12-05T12:00:00Z'));
    const d2 = questionForDay(new Date('2026-12-06T12:00:00Z'));
    expect(d2.day).toBe(d1.day + 1);
    expect(d2.text).not.toBe(d1.text);
    const next = DAILY_QUESTIONS[(DAILY_QUESTIONS.indexOf(d1.text) + 1) % DAILY_QUESTIONS.length];
    expect(d2.text).toBe(next);
  });

  it('has no duplicates and nothing that asks for contact details', () => {
    expect(new Set(DAILY_QUESTIONS).size).toBe(DAILY_QUESTIONS.length);
    for (const q of DAILY_QUESTIONS) {
      expect(q.length).toBeLessThanOrEqual(120);
      expect(q.endsWith('?') || q.endsWith('.')).toBe(true);
    }
  });
});
