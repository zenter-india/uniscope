import { Prisma } from '@prisma/client';
import type {
  InsightKind,
  InsightSort,
} from './dto/insights-query.dto.js';

/** Which side of a chat or call request a list ranks. */
export type InsightSide = 'mentor' | 'aspirant';

export interface RankingParams {
  side: InsightSide;
  since: Date;
  until: Date;
  kind: InsightKind;
  outcome: 'all' | 'connected';
  sort: InsightSort;
  q?: string;
  accountType: 'all' | 'aspirant' | 'mentor';
  minRequests: number;
  hasNumber: boolean;
  includeExcluded: boolean;
  limit: number;
}

/** Accounts that are not real people to follow up with. */
const DELETED_NAME_PATTERN = 'deleted\\_user\\_%';

/** Internal and test accounts, by name (lowercase). The company account and
 * the developer test account both show up with real-looking chats. */
export const INTERNAL_ACCOUNT_NAMES = ['test', 'uniscope'] as const;

/** A dummy number from the website form, e.g. +919999999999. */
const DUMMY_PHONE = '^\\+91(9{10}|0{10}|1234567890)$';

/** Escapes % and _ so a typed search is matched as plain text. */
export function likePattern(text: string): string {
  return `%${text.replace(/[\\%_]/g, (c) => `\\${c}`)}%`;
}

/** ORDER BY, from a fixed list (never text from the request). */
const ORDER: Record<InsightSort, Prisma.Sql> = {
  total: Prisma.sql`total DESC, people DESC, last_at DESC`,
  people: Prisma.sql`people DESC, total DESC, last_at DESC`,
  chats: Prisma.sql`chats DESC, total DESC, last_at DESC`,
  calls: Prisma.sql`calls DESC, total DESC, last_at DESC`,
  connected: Prisma.sql`connected DESC, total DESC, last_at DESC`,
  last: Prisma.sql`last_at DESC, total DESC`,
};

/**
 * One query for both lists: who is asked (mentors) or who asks (aspirants),
 * counted over the sessions table, with every filter applied in SQL.
 * `matches` is how many people match before the limit (a window over the
 * grouped rows, which Postgres evaluates after HAVING and before LIMIT).
 * Counterpart is the other side (mentor for an aspirant, aspirant for a
 * mentor).
 */
export function buildRankingQuery(p: RankingParams): Prisma.Sql {
  const person = p.side === 'mentor' ? Prisma.sql`s.mentor_id` : Prisma.sql`s.aspirant_id`;
  const other = p.side === 'mentor' ? Prisma.sql`s.aspirant_id` : Prisma.sql`s.mentor_id`;

  const where: Prisma.Sql[] = [
    Prisma.sql`s.requested_at >= ${p.since}`,
    Prisma.sql`s.requested_at < ${p.until}`,
  ];
  if (p.kind === 'chat') where.push(Prisma.sql`s.type = 'CHAT'`);
  if (p.kind === 'call') where.push(Prisma.sql`s.type = 'AUDIO_CALL'`);
  if (p.outcome === 'connected') {
    where.push(Prisma.sql`s.status IN ('IN_PROGRESS', 'COMPLETED')`);
  }
  if (p.side === 'aspirant' && p.accountType === 'aspirant') {
    where.push(Prisma.sql`u.role = 'ASPIRANT'`);
  }
  if (p.side === 'aspirant' && p.accountType === 'mentor') {
    where.push(Prisma.sql`u.role = 'MENTOR'`);
  }
  if (!p.includeExcluded) {
    where.push(Prisma.sql`u.deleted_at IS NULL`);
    where.push(Prisma.sql`u.display_name NOT LIKE ${DELETED_NAME_PATTERN}`);
    where.push(Prisma.sql`u.role <> 'ADMIN'`);
    where.push(
      Prisma.sql`lower(u.display_name) NOT IN (${Prisma.join([...INTERNAL_ACCOUNT_NAMES])})`,
    );
    where.push(
      Prisma.sql`NOT EXISTS (SELECT 1 FROM enrollment_leads dl WHERE dl.converted_user_id = u.id AND dl.phone ~ ${DUMMY_PHONE})`,
    );
  }
  if (p.q) {
    const like = likePattern(p.q);
    where.push(
      Prisma.sql`(u.display_name ILIKE ${like} OR u.unique_id ILIKE ${like})`,
    );
  }
  if (p.hasNumber) {
    where.push(
      Prisma.sql`(u.phone_encrypted IS NOT NULL OR EXISTS (SELECT 1 FROM enrollment_leads nl WHERE nl.converted_user_id = u.id AND nl.phone IS NOT NULL))`,
    );
  }

  return Prisma.sql`
    SELECT
      u.id AS user_id,
      u.unique_id,
      u.display_name,
      u.role::text AS role,
      count(*)::int AS total,
      (count(*) FILTER (WHERE s.type = 'CHAT'))::int AS chats,
      (count(*) FILTER (WHERE s.type = 'AUDIO_CALL'))::int AS calls,
      (count(*) FILTER (WHERE s.status IN ('IN_PROGRESS', 'COMPLETED')))::int AS connected,
      count(DISTINCT ${other})::int AS people,
      max(s.requested_at) AS last_at,
      (count(*) OVER ())::int AS matches
    FROM sessions s
    JOIN users u ON u.id = ${person}
    WHERE ${Prisma.join(where, ' AND ')}
    GROUP BY u.id, u.unique_id, u.display_name, u.role
    HAVING count(*) >= ${p.minRequests}
    ORDER BY ${ORDER[p.sort]}
    LIMIT ${p.limit}`;
}
