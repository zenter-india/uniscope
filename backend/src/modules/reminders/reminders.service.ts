import { Injectable, Logger } from '@nestjs/common';
import { Interval } from '@nestjs/schedule';
import {
  NotificationType,
  Prisma,
  SessionStatus,
  SessionType,
} from '@prisma/client';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import type { SendNotificationParams } from '../notifications/notifications.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { SettingsService } from '../settings/settings.service.js';

const HOUR_MS = 60 * 60_000;
const DAY_MS = 24 * HOUR_MS;

/** How often the sweep runs. Reminders are measured in hours, so a coarse
 * tick is plenty — and every tick that is not in quiet hours costs a
 * database round trip. */
export const REMINDER_SWEEP_INTERVAL_MS = 30 * 60_000;

/** Anything unread / unanswered for longer than this is stale: not counted
 * and never reminded about. It also bounds how much history one sweep
 * scans, and stops the first run after a deploy from reminding people about
 * months-old conversations. */
export const REMINDER_MAX_AGE_DAYS = 7;

/** Most reminders sent per sweep; whoever is left waits for the next tick.
 * Keeps one run (and the push provider) from being hit with a burst. */
export const MAX_REMINDERS_PER_SWEEP = 200;

/** Most people one sweep looks at per reminder kind. */
const MAX_CANDIDATES = 500;

/** No reminders overnight in India: 9 PM up to (not including) 8 AM IST.
 * Whatever came due is sent by the first sweep after 8 AM. */
export const QUIET_START_HOUR_IST = 21;
export const QUIET_END_HOUR_IST = 8;
const IST_OFFSET_MINUTES = 330;

export const MESSAGE_REMINDER_TITLE = 'You have unread messages';
export const CALL_REMINDER_TITLE = 'Call requests are waiting for you';

const SETTING_KEYS = [
  'messageReminderAfterHours',
  'messageReminderRepeatHours',
  'callReminderAfterHours',
  'callReminderRepeatHours',
];

/** True during the overnight no-reminder window (India time). */
export function isQuietTimeIst(now: Date): boolean {
  const istMinutes =
    (now.getUTCHours() * 60 + now.getUTCMinutes() + IST_OFFSET_MINUTES) % 1440;
  const hour = Math.floor(istMinutes / 60);
  return hour >= QUIET_START_HOUR_IST || hour < QUIET_END_HOUR_IST;
}

/**
 * Whether a reminder should go out now for a person whose oldest waiting
 * item arrived at `oldest`.
 * - Not before the item has waited `afterHours`.
 * - The first reminder for a waiting batch: none sent since `oldest` (a
 *   reminder from before it belongs to an earlier batch).
 * - After that, again only if `repeatHours` is set and has passed since the
 *   last one. `repeatHours` 0 means "once per batch".
 */
export function isReminderDue(args: {
  oldest: Date;
  lastReminderAt: Date | undefined;
  now: Date;
  afterHours: number;
  repeatHours: number;
}): boolean {
  const { oldest, lastReminderAt, now, afterHours, repeatHours } = args;
  if (now.getTime() - oldest.getTime() < afterHours * HOUR_MS) return false;
  if (!lastReminderAt || lastReminderAt.getTime() < oldest.getTime()) {
    return true;
  }
  return (
    repeatHours > 0 &&
    now.getTime() - lastReminderAt.getTime() >= repeatHours * HOUR_MS
  );
}

const plural = (n: number, one: string, many: string) => (n === 1 ? one : many);

interface UnreadRow {
  userId: string;
  unread: number;
  senders: number;
  oldest: Date;
}

/**
 * Reminders for things people have not dealt with:
 * - chat messages unread for a while ("you have 3 unread messages"), to
 *   whoever received them;
 * - call requests a mentor has not answered ("2 call requests waiting").
 *
 * How long to wait and how often to repeat are admin-tunable settings (see
 * settings.registry.ts), so no deploy is needed to change them.
 *
 * Built to be cheap to run: one aggregate query per kind for ALL people
 * (never one per person), one batched lookup of earlier reminders, no
 * database work at all in quiet hours or when switched off, a cap on sends
 * per sweep, and no new tables or columns — "already reminded" is read from
 * the notification history, the same way PayoutsService does it.
 */
@Injectable()
export class RemindersService {
  private readonly logger = new Logger(RemindersService.name);
  private running = false;

  constructor(
    private readonly prisma: PrismaService,
    private readonly notifications: NotificationsService,
    private readonly settings: SettingsService,
  ) {}

  @Interval(REMINDER_SWEEP_INTERVAL_MS)
  async sweep(): Promise<void> {
    // A slow sweep must never overlap the next tick.
    if (this.running) return;
    this.running = true;
    try {
      const sent = await this.runSweep(new Date());
      if (sent.messages + sent.calls > 0) {
        this.logger.log(
          `Sent ${sent.messages} unread-message and ${sent.calls} call-request reminder(s)`,
        );
      }
    } catch (err) {
      this.logger.error(`Reminder sweep failed: ${err}`);
    } finally {
      this.running = false;
    }
  }

  async runSweep(now: Date): Promise<{ messages: number; calls: number }> {
    // Quiet hours: no database work at all.
    if (isQuietTimeIst(now)) return { messages: 0, calls: 0 };

    const s = await this.settings.getNumbers(SETTING_KEYS);
    const messageAfter = s['messageReminderAfterHours'] ?? 0;
    const callAfter = s['callReminderAfterHours'] ?? 0;

    let budget = MAX_REMINDERS_PER_SWEEP;
    let messages = 0;
    let calls = 0;
    if (messageAfter > 0) {
      messages = await this.remindUnreadMessages(
        now,
        messageAfter,
        s['messageReminderRepeatHours'] ?? 0,
        budget,
      );
      budget -= messages;
    }
    if (callAfter > 0 && budget > 0) {
      calls = await this.remindWaitingCallRequests(
        now,
        callAfter,
        s['callReminderRepeatHours'] ?? 0,
        budget,
      );
    }
    return { messages, calls };
  }

  /** Same "unread" meaning as the Sessions tab badge: messages from the
   * other person in a chat session, newer than this user's last read of
   * that chat (or any, if they never opened it). One query for everyone. */
  private async remindUnreadMessages(
    now: Date,
    afterHours: number,
    repeatHours: number,
    budget: number,
  ): Promise<number> {
    const windowStart = new Date(
      now.getTime() - REMINDER_MAX_AGE_DAYS * DAY_MS,
    );
    const cutoff = new Date(now.getTime() - afterHours * HOUR_MS);

    const rows = await this.prisma.$queryRaw<UnreadRow[]>(Prisma.sql`
      SELECT r.user_id AS "userId",
             COUNT(*)::int AS "unread",
             COUNT(DISTINCT m.sender_id)::int AS "senders",
             MIN(m.created_at) AS "oldest"
      FROM chat_messages m
      JOIN chat_channels c ON c.id = m.channel_id AND c.type = 'SESSION'
      JOIN sessions s ON s.id = c.session_id
      CROSS JOIN LATERAL (VALUES (s.aspirant_id), (s.mentor_id)) AS r(user_id)
      JOIN users u ON u.id = r.user_id
        AND u.is_active AND NOT u.is_banned AND u.deleted_at IS NULL
      LEFT JOIN chat_channel_reads cr
        ON cr.channel_id = c.id AND cr.user_id = r.user_id
      WHERE m.created_at >= ${windowStart}
        AND m.sender_id <> r.user_id
        AND (cr.last_read_at IS NULL OR m.created_at > cr.last_read_at)
      GROUP BY r.user_id
      HAVING MIN(m.created_at) <= ${cutoff}
      ORDER BY MIN(m.created_at)
      LIMIT ${MAX_CANDIDATES}
    `);
    if (rows.length === 0) return 0;

    const last = await this.lastReminders(
      rows.map((r) => r.userId),
      NotificationType.MESSAGE,
      MESSAGE_REMINDER_TITLE,
      windowStart,
    );

    let sent = 0;
    for (const row of rows) {
      if (sent >= budget) break;
      if (
        !isReminderDue({
          oldest: row.oldest,
          lastReminderAt: last.get(row.userId),
          now,
          afterHours,
          repeatHours,
        })
      ) {
        continue;
      }
      const n = row.unread;
      const from = row.senders > 1 ? ` from ${row.senders} people` : '';
      const ok = await this.sendOne({
        userId: row.userId,
        type: NotificationType.MESSAGE,
        title: MESSAGE_REMINDER_TITLE,
        body: `You have ${n} unread ${plural(n, 'message', 'messages')}${from}. Open Uniscope to read ${plural(n, 'it', 'them')}.`,
        metadata: {
          kind: 'unread_messages_reminder',
          unreadCount: String(n),
        },
      });
      if (ok) sent += 1;
    }
    return sent;
  }

  /** Call requests a mentor has not answered. Nothing expires a PENDING
   * request on its own, and the student's money stays on hold until the
   * mentor accepts or declines — so a nudge is worth it. */
  private async remindWaitingCallRequests(
    now: Date,
    afterHours: number,
    repeatHours: number,
    budget: number,
  ): Promise<number> {
    const windowStart = new Date(
      now.getTime() - REMINDER_MAX_AGE_DAYS * DAY_MS,
    );
    const cutoff = new Date(now.getTime() - afterHours * HOUR_MS);

    const rows = await this.prisma.session.groupBy({
      by: ['mentorId'],
      where: {
        type: SessionType.AUDIO_CALL,
        status: SessionStatus.PENDING,
        requestedAt: { gte: windowStart },
        mentor: { isActive: true, isBanned: false, deletedAt: null },
      },
      having: { requestedAt: { _min: { lte: cutoff } } },
      _count: { _all: true },
      _min: { requestedAt: true },
      orderBy: { _min: { requestedAt: 'asc' } },
      take: MAX_CANDIDATES,
    });
    if (rows.length === 0) return 0;

    const last = await this.lastReminders(
      rows.map((r) => r.mentorId),
      NotificationType.SYSTEM,
      CALL_REMINDER_TITLE,
      windowStart,
    );

    let sent = 0;
    for (const row of rows) {
      if (sent >= budget) break;
      const oldest = row._min.requestedAt;
      if (!oldest) continue;
      if (
        !isReminderDue({
          oldest,
          lastReminderAt: last.get(row.mentorId),
          now,
          afterHours,
          repeatHours,
        })
      ) {
        continue;
      }
      const n = row._count._all;
      const ok = await this.sendOne({
        userId: row.mentorId,
        type: NotificationType.SYSTEM,
        title: CALL_REMINDER_TITLE,
        body: `You have ${n} call ${plural(n, 'request', 'requests')} waiting for a reply. Open Uniscope to accept or decline ${plural(n, 'it', 'them')}.`,
        metadata: {
          kind: 'waiting_call_requests_reminder',
          waitingCount: String(n),
        },
      });
      if (ok) sent += 1;
    }
    return sent;
  }

  /** The time of each person's most recent reminder of this kind, in one
   * query. Cleared (soft-deleted) notifications still count, so dismissing
   * one does not trigger another. */
  private async lastReminders(
    userIds: string[],
    type: NotificationType,
    title: string,
    since: Date,
  ): Promise<Map<string, Date>> {
    const rows = await this.prisma.notification.groupBy({
      by: ['userId'],
      where: {
        userId: { in: userIds },
        type,
        title,
        createdAt: { gte: since },
      },
      _max: { createdAt: true },
    });
    const out = new Map<string, Date>();
    for (const r of rows) {
      if (r._max.createdAt) out.set(r.userId, r._max.createdAt);
    }
    return out;
  }

  /** One person failing must not stop the rest of the batch. */
  private async sendOne(params: SendNotificationParams): Promise<boolean> {
    try {
      await this.notifications.send(params);
      return true;
    } catch (err) {
      this.logger.warn(`Reminder for ${params.userId} failed: ${err}`);
      return false;
    }
  }
}
