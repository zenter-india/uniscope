import { SETTINGS_REGISTRY } from './settings.registry.js';

describe('SETTINGS_REGISTRY', () => {
  it('has unique keys', () => {
    const keys = SETTINGS_REGISTRY.map((d) => d.key);
    expect(new Set(keys).size).toBe(keys.length);
  });

  it.each(SETTINGS_REGISTRY.map((d) => [d.key, d] as const))(
    '%s: default sits inside its allowed range',
    (_key, def) => {
      expect(def.min).toBeLessThanOrEqual(def.default);
      expect(def.default).toBeLessThanOrEqual(def.max);
    },
  );

  it('shows the four reminder settings on the admin Settings page', () => {
    for (const key of [
      'messageReminderAfterHours',
      'messageReminderRepeatHours',
      'callReminderAfterHours',
      'callReminderRepeatHours',
    ]) {
      const def = SETTINGS_REGISTRY.find((d) => d.key === key);
      expect(def).toBeDefined();
      expect(def?.hidden).toBeFalsy();
    }
  });
});
