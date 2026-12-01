import 'reflect-metadata';
import type { Prisma } from '@prisma/client';
import type { PrismaService } from '../../database/prisma/prisma.service.js';
import type { NotificationsService } from '../notifications/notifications.service.js';
import type { SettingsService } from '../settings/settings.service.js';
import {
  MAX_REMINDERS_PER_SWEEP,
  RemindersService,
  isQuietTimeIst,
  isReminderDue,
} from './reminders.service.js';

const HOUR = 3_600_000;
/** 12:00 noon India time — well outside quiet hours. */
const NOON_IST = new Date('2026-12-02T06:30:00Z');
const ago = (hours: number) => new Date(NOON_IST.getTime() - hours * HOUR);

type Row = Record<string, unknown>;

function build(settings: Record<string, number> = {}) {
  const queryRaw = jest.fn<Promise<Row[]>, [Prisma.Sql]>();
  const notificationGroupBy = jest.fn<Promise<Row[]>, [unknown]>();
  const sessionGroupBy = jest.fn<Promise<Row[]>, [unknown]>();
  const send = jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({});
  const getNumbers = jest.fn<Promise<Record<string, number>>, [string[]]>();
  getNumbers.mockResolvedValue({
    messageReminderAfterHours: 24,
    messageReminderRepeatHours: 0,
    callReminderAfterHours: 24,
    callReminderRepeatHours: 0,
    ...settings,
  });
  queryRaw.mockResolvedValue([]);
  notificationGroupBy.mockResolvedValue([]);
  sessionGroupBy.mockResolvedValue([]);

  const prisma = {
    $queryRaw: queryRaw,
    notification: { groupBy: notificationGroupBy },
    session: { groupBy: sessionGroupBy },
  } as unknown as PrismaService;
  const service = new RemindersService(
    prisma,
    { send } as unknown as NotificationsService,
    { getNumbers } as unknown as SettingsService,
  );
  return {
    service,
    queryRaw,
    notificationGroupBy,
    sessionGroupBy,
    send,
    getNumbers,
  };
}

describe('isQuietTimeIst', () => {
  it.each([
    ['2026-12-02T15:29:00Z', false], // 20:59 IST
    ['2026-12-02T15:30:00Z', true], // 21:00 IST
    ['2026-12-02T21:00:00Z', true], // 02:30 IST
    ['2026-12-03T02:29:00Z', true], // 07:59 IST
    ['2026-12-03T02:30:00Z', false], // 08:00 IST
    ['2026-12-02T06:30:00Z', false], // noon IST
  ])('%s -> quiet=%s', (iso, quiet) => {
    expect(isQuietTimeIst(new Date(iso))).toBe(quiet);
  });
});

describe('isReminderDue', () => {
  const base = { now: NOON_IST, afterHours: 24, repeatHours: 0 };

  it('waits until the item is old enough', () => {
    expect(
      isReminderDue({ ...base, oldest: ago(23), lastReminderAt: undefined }),
    ).toBe(false);
  });

  it('sends the first reminder once it is old enough', () => {
    expect(
      isReminderDue({ ...base, oldest: ago(25), lastReminderAt: undefined }),
    ).toBe(true);
  });

  it('treats a reminder from before the oldest item as an earlier batch', () => {
    expect(
      isReminderDue({ ...base, oldest: ago(25), lastReminderAt: ago(80) }),
    ).toBe(true);
  });

  it('sends only once when repeat is 0', () => {
    expect(
      isReminderDue({ ...base, oldest: ago(60), lastReminderAt: ago(30) }),
    ).toBe(false);
  });

  it('repeats only after the repeat time has passed', () => {
    const repeating = { ...base, repeatHours: 24, oldest: ago(100) };
    expect(isReminderDue({ ...repeating, lastReminderAt: ago(10) })).toBe(
      false,
    );
    expect(isReminderDue({ ...repeating, lastReminderAt: ago(25) })).toBe(true);
  });
});

describe('RemindersService.runSweep', () => {
  it('does no database work in quiet hours', async () => {
    const t = build();
    const out = await t.service.runSweep(new Date('2026-12-02T18:00:00Z')); // 23:30 IST
    expect(out).toEqual({ messages: 0, calls: 0 });
    expect(t.getNumbers).not.toHaveBeenCalled();
    expect(t.queryRaw).not.toHaveBeenCalled();
    expect(t.sessionGroupBy).not.toHaveBeenCalled();
  });

  it('runs no queries for a reminder that is switched off', async () => {
    const t = build({
      messageReminderAfterHours: 0,
      callReminderAfterHours: 0,
    });
    await t.service.runSweep(NOON_IST);
    expect(t.getNumbers).toHaveBeenCalledTimes(1);
    expect(t.queryRaw).not.toHaveBeenCalled();
    expect(t.sessionGroupBy).not.toHaveBeenCalled();
    expect(t.send).not.toHaveBeenCalled();
  });

  it('reminds people whose messages have waited, and skips the rest', async () => {
    const t = build();
    t.queryRaw.mockResolvedValue([
      { userId: 'u1', unread: 3, senders: 2, oldest: ago(30) },
      { userId: 'u2', unread: 1, senders: 1, oldest: ago(30) }, // already reminded
    ]);
    t.notificationGroupBy.mockResolvedValue([
      { userId: 'u2', _max: { createdAt: ago(5) } },
    ]);

    const out = await t.service.runSweep(NOON_IST);

    expect(out.messages).toBe(1);
    expect(t.send).toHaveBeenCalledTimes(1);
    expect(t.send).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'u1',
        type: 'MESSAGE',
        title: 'You have unread messages',
        body: 'You have 3 unread messages from 2 people. Open Uniscope to read them.',
      }),
    );
    // One aggregate query and one history lookup — never one per person.
    expect(t.queryRaw).toHaveBeenCalledTimes(1);
    expect(t.notificationGroupBy).toHaveBeenCalledTimes(1);
  });

  it('uses singular wording for one message from one person', async () => {
    const t = build();
    t.queryRaw.mockResolvedValue([
      { userId: 'u1', unread: 1, senders: 1, oldest: ago(30) },
    ]);
    await t.service.runSweep(NOON_IST);
    expect(t.send).toHaveBeenCalledWith(
      expect.objectContaining({
        body: 'You have 1 unread message. Open Uniscope to read it.',
      }),
    );
  });

  it('repeats the message reminder when the admin set a repeat time', async () => {
    const t = build({ messageReminderRepeatHours: 24 });
    t.queryRaw.mockResolvedValue([
      { userId: 'u1', unread: 2, senders: 1, oldest: ago(100) },
    ]);
    t.notificationGroupBy.mockResolvedValue([
      { userId: 'u1', _max: { createdAt: ago(30) } },
    ]);
    const out = await t.service.runSweep(NOON_IST);
    expect(out.messages).toBe(1);
  });

  it('reminds a mentor about call requests that are still waiting', async () => {
    const t = build();
    t.sessionGroupBy.mockResolvedValue([
      { mentorId: 'm1', _count: { _all: 2 }, _min: { requestedAt: ago(30) } },
      { mentorId: 'm2', _count: { _all: 1 }, _min: { requestedAt: ago(26) } },
    ]);
    t.notificationGroupBy.mockResolvedValue([
      { userId: 'm2', _max: { createdAt: ago(2) } },
    ]);

    const out = await t.service.runSweep(NOON_IST);

    expect(out.calls).toBe(1);
    expect(t.send).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'm1',
        type: 'SYSTEM',
        title: 'Call requests are waiting for you',
        body: 'You have 2 call requests waiting for a reply. Open Uniscope to accept or decline them.',
      }),
    );
  });

  it('keeps going when one reminder fails to send', async () => {
    const t = build();
    t.queryRaw.mockResolvedValue([
      { userId: 'u1', unread: 1, senders: 1, oldest: ago(30) },
      { userId: 'u2', unread: 1, senders: 1, oldest: ago(30) },
    ]);
    t.send.mockRejectedValueOnce(new Error('push down'));
    const out = await t.service.runSweep(NOON_IST);
    expect(t.send).toHaveBeenCalledTimes(2);
    expect(out.messages).toBe(1);
  });

  it('caps the sends per sweep and leaves the call reminders for the next one', async () => {
    const t = build();
    t.queryRaw.mockResolvedValue(
      Array.from({ length: MAX_REMINDERS_PER_SWEEP + 50 }, (_, i) => ({
        userId: `u${i}`,
        unread: 1,
        senders: 1,
        oldest: ago(30),
      })),
    );
    const out = await t.service.runSweep(NOON_IST);
    expect(out.messages).toBe(MAX_REMINDERS_PER_SWEEP);
    expect(out.calls).toBe(0);
    expect(t.sessionGroupBy).not.toHaveBeenCalled();
  });
});
