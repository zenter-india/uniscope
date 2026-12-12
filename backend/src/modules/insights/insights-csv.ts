import { toCsv } from '../money/money-csv.js';
import type { InsightRow } from './insights.service.js';

/** Plain "+" and digits: a number to copy and dial, safe to write as it is. */
const PLAIN_PHONE = /^\+\d{6,15}$/;

const day = (iso: string) => iso.slice(0, 10);

/**
 * The list on screen as a CSV. The mentors list counts requests received and
 * the aspirants list counts requests started, so the column names differ.
 */
export function insightsCsv(
  rows: readonly InsightRow[],
  side: 'mentor' | 'aspirant',
): string {
  const asked = side === 'mentor' ? 'received' : 'started';
  const people = side === 'mentor' ? 'Different aspirants' : 'Different mentors';
  return toCsv(
    rows,
    [
      ['Rank', (r) => r.rank],
      ['Unique ID', (r) => r.uniqueId],
      ['Name', (r) => r.name],
      ['Account type', (r) => r.accountType],
      [`Requests ${asked}`, (r) => r.total],
      [`Chat requests ${asked}`, (r) => r.chats],
      [`Call requests ${asked}`, (r) => r.calls],
      ['Went ahead (accepted)', (r) => r.connected],
      [people, (r) => r.people],
      ['Last request', (r) => day(r.lastAt)],
      ['Mobile number', (r) => r.phone],
      [
        'Number from',
        (r) =>
          r.phoneSource === 'website'
            ? 'Website sign-up'
            : r.phoneSource === 'app'
              ? 'App login'
              : 'Not stored',
      ],
    ],
    (text) => PLAIN_PHONE.test(text),
  );
}
