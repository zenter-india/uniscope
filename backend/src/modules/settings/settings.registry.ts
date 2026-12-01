/**
 * The full set of admin-tunable operational knobs. Deliberately narrow —
 * only numeric values that are read in one contained place and safe to
 * change without re-deriving other logic (contrast e.g. the flat mentor
 * ₹10/min rate or the free-tier grant, which are load-bearing for the
 * Uniminute conversion / DB column defaults and are NOT here — see
 * CLAUDE.md's locked-in business model decisions).
 *
 * Add a new setting by adding a row here and reading it via
 * `SettingsService.getNumber(key)` wherever the old hardcoded constant was
 * used — nothing else needs to change; a setting with no row in the DB
 * just falls back to `default`.
 */
export interface SettingDef {
  key: string;
  label: string;
  description: string;
  unit: string;
  default: number;
  min: number;
  max: number;
  /** Still read by the code (with its default), but not shown on the admin
   * Settings page. */
  hidden?: boolean;
}

export const SETTINGS_REGISTRY: SettingDef[] = [
  {
    key: 'payoutCooldownDays',
    label: 'Payout request cooldown',
    description:
      'How often a mentor may request a payout — once every N days, for whatever they\'ve earned since their last request. Also used as the cooldown for the "you have earnings to withdraw" reminder.',
    unit: 'days',
    default: 7,
    min: 1,
    max: 30,
  },
  {
    key: 'payoutOverdueHours',
    label: 'Payout overdue SLA',
    description:
      'How long a PENDING/PROCESSING payout request can sit before the admin panel flags it "Overdue". Display-only — never blocks or auto-processes anything.',
    unit: 'hours',
    default: 48,
    min: 1,
    max: 336,
  },
  // ---- UNI-43 Refer & Earn ----
  {
    key: 'referralsEnabled',
    label: 'Refer & Earn on (1) / paused (0)',
    description:
      'Paused stops anyone adding a new invite code. Referrals that already exist still pay out as normal.',
    unit: '',
    default: 1,
    min: 0,
    max: 1,
    hidden: true,
  },
  {
    key: 'referralMonthlyLimit',
    label: 'Referral rewards per person per month',
    description:
      'Most rewards one person can earn in a calendar month. 0 = no limit. Extra qualifying referrals are marked "Limit reached" and not paid.',
    unit: 'rewards',
    default: 0,
    min: 0,
    max: 1000,
    hidden: true,
  },
  {
    key: 'referralNudgeDays',
    label: 'Remind invited mentors after',
    description:
      'An invited mentor who has not sent their college ID by then gets one reminder to finish verification.',
    unit: 'days',
    default: 2,
    min: 1,
    max: 30,
    hidden: true,
  },
  // ---- Reminders (see RemindersService) ----
  // Never sent between 9 PM and 8 AM India time; anything due then goes out
  // the next morning. Things unread/unanswered for over 7 days are treated
  // as stale and never reminded about.
  {
    key: 'messageReminderAfterHours',
    label: 'Unread message reminder: send after',
    description:
      'Someone who has had an unread chat message for this many hours gets one notification saying how many messages are waiting. 0 turns this reminder off. Not sent between 9 PM and 8 AM India time.',
    unit: 'hours',
    default: 24,
    min: 0,
    max: 168,
  },
  {
    key: 'messageReminderRepeatHours',
    label: 'Unread message reminder: repeat every',
    description:
      'While the messages are still unread, send the reminder again this often. 0 = send it only once. Messages unread for more than 7 days are not reminded about.',
    unit: 'hours',
    default: 0,
    min: 0,
    max: 168,
  },
  {
    key: 'callReminderAfterHours',
    label: 'Waiting call request reminder: send after',
    description:
      'A mentor who has had a call request waiting for a reply for this many hours gets one notification saying how many are waiting. 0 turns this reminder off. Not sent between 9 PM and 8 AM India time.',
    unit: 'hours',
    default: 24,
    min: 0,
    max: 168,
  },
  {
    key: 'callReminderRepeatHours',
    label: 'Waiting call request reminder: repeat every',
    description:
      'While the request is still waiting, send the reminder again this often. 0 = send it only once. Requests waiting for more than 7 days are not reminded about.',
    unit: 'hours',
    default: 0,
    min: 0,
    max: 168,
  },
];

export const SETTINGS_BY_KEY = new Map(
  SETTINGS_REGISTRY.map((d) => [d.key, d]),
);
