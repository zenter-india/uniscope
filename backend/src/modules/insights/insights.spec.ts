import 'reflect-metadata';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import { CSV_BOM } from '../money/money-csv';
import {
  buildRankingQuery,
  likePattern,
  type RankingParams,
} from './insights-ranking';
import { insightsCsv } from './insights-csv';
import { InsightsService, type InsightRow } from './insights.service';

const BASE: RankingParams = {
  side: 'mentor',
  since: new Date('2026-11-01T00:00:00Z'),
  until: new Date('2026-12-01T00:00:00Z'),
  kind: 'both',
  outcome: 'all',
  sort: 'total',
  accountType: 'all',
  minRequests: 1,
  hasNumber: false,
  includeExcluded: false,
  limit: 30,
};
const sql = (over: Partial<RankingParams> = {}) =>
  buildRankingQuery({ ...BASE, ...over });
const text = (over: Partial<RankingParams> = {}) =>
  sql(over).sql.replace(/\s+/g, ' ');
/** Only the WHERE part: the SELECT always counts chats, calls and accepted. */
const where = (over: Partial<RankingParams> = {}) =>
  text(over).split(' WHERE s.requested_at')[1].split(' GROUP BY')[0];

describe('buildRankingQuery', () => {
  it('ranks the mentor side by mentor_id and counts different aspirants', () => {
    const t = text();
    expect(t).toContain('JOIN users u ON u.id = s.mentor_id');
    expect(t).toContain('count(DISTINCT s.aspirant_id)');
  });

  it('ranks the aspirant side by aspirant_id and counts different mentors', () => {
    const t = text({ side: 'aspirant' });
    expect(t).toContain('JOIN users u ON u.id = s.aspirant_id');
    expect(t).toContain('count(DISTINCT s.mentor_id)');
  });

  it('takes the date range and the limit as parameters, never as text', () => {
    const q = sql({ limit: 50 });
    expect(q.values).toContain(50);
    expect(q.values).toEqual(
      expect.arrayContaining([BASE.since, BASE.until]),
    );
    expect(q.sql).not.toContain('50');
  });

  it('filters by kind', () => {
    expect(text({ kind: 'chat' })).toContain("s.type = 'CHAT'");
    expect(text({ kind: 'call' })).toContain("s.type = 'AUDIO_CALL'");
    expect(where({ kind: 'both' })).not.toContain('s.type');
  });

  it('can count only requests that went ahead', () => {
    expect(where({ outcome: 'connected' })).toContain(
      "s.status IN ('IN_PROGRESS', 'COMPLETED')",
    );
    expect(where({ outcome: 'all' })).not.toContain('s.status');
  });

  it('leaves out deleted, admin and internal accounts unless asked', () => {
    const t = text();
    expect(t).toContain('u.deleted_at IS NULL');
    expect(t).toContain("u.role <> 'ADMIN'");
    expect(t).toContain('NOT LIKE');
    const all = text({ includeExcluded: true });
    expect(all).not.toContain('u.deleted_at IS NULL');
    expect(all).not.toContain("u.role <> 'ADMIN'");
  });

  it('filters the aspirant list by who started the request', () => {
    expect(text({ side: 'aspirant', accountType: 'mentor' })).toContain(
      "u.role = 'MENTOR'",
    );
    expect(text({ side: 'aspirant', accountType: 'aspirant' })).toContain(
      "u.role = 'ASPIRANT'",
    );
    // The mentors list is always mentors: the filter does not apply there.
    expect(text({ side: 'mentor', accountType: 'aspirant' })).not.toContain(
      "u.role = 'ASPIRANT'",
    );
  });

  it('searches name or unique ID as plain text, escaped', () => {
    const q = sql({ q: '50%_off' });
    expect(q.sql).toContain('u.display_name ILIKE');
    expect(q.sql).toContain('u.unique_id ILIKE');
    expect(q.values).toContain('%50\\%\\_off%');
    expect(likePattern('a\\b')).toBe('%a\\\\b%');
  });

  it('can keep only people with a number on file', () => {
    expect(text({ hasNumber: true })).toContain('u.phone_encrypted IS NOT NULL');
    expect(text({ hasNumber: false })).not.toContain(
      'u.phone_encrypted IS NOT NULL',
    );
  });

  it('applies the minimum request count after grouping', () => {
    const q = sql({ minRequests: 5 });
    expect(q.sql).toContain('HAVING count(*) >=');
    expect(q.values).toContain(5);
  });

  it.each([
    ['total', 'total DESC'],
    ['people', 'people DESC, total DESC'],
    ['chats', 'chats DESC'],
    ['calls', 'calls DESC'],
    ['connected', 'connected DESC'],
    ['last', 'last_at DESC, total DESC'],
  ] as const)('sorts by %s', (sort, expected) => {
    expect(text({ sort })).toContain(`ORDER BY ${expected}`);
  });
});

describe('insightsCsv', () => {
  const row = (over: Partial<InsightRow> = {}): InsightRow => ({
    rank: 1,
    userId: 'u1',
    uniqueId: 'M11260000001',
    name: 'Dr A',
    accountType: 'Mentor',
    total: 9,
    chats: 7,
    calls: 2,
    connected: 5,
    people: 8,
    lastAt: '2026-12-06T10:00:00.000Z',
    phone: '+919876543210',
    phoneSource: 'website',
    ...over,
  });

  it('starts with a byte-order mark and names the columns for the side', () => {
    const csv = insightsCsv([row()], 'mentor');
    expect(csv.startsWith(CSV_BOM)).toBe(true);
    expect(csv).toContain('"Requests received"');
    expect(csv).toContain('"Different aspirants"');
    const asp = insightsCsv([row()], 'aspirant');
    expect(asp).toContain('"Requests started"');
    expect(asp).toContain('"Different mentors"');
  });

  it('writes a phone number plainly and says where it came from', () => {
    const line = insightsCsv([row()], 'mentor').split('\n')[1];
    expect(line).toContain(',"+919876543210",');
    expect(line).toContain('"Website sign-up"');
    expect(line).toContain('"2026-12-06"');
  });

  it('marks a missing number, and guards a name that looks like a formula', () => {
    const csv = insightsCsv(
      [row({ phone: null, phoneSource: null, name: '=HYPERLINK("x")' })],
      'mentor',
    );
    expect(csv).toContain('"Not stored"');
    expect(csv).toContain(`"'=HYPERLINK(""x"")"`);
  });
});

describe('InsightsService', () => {
  const queryRaw = jest.fn<Promise<unknown>, [Prisma.Sql]>();
  const userFindMany = jest.fn();
  const leadFindMany = jest.fn();
  const build = () =>
    new InsightsService({
      $queryRaw: queryRaw,
      user: { findMany: userFindMany },
      enrollmentLead: { findMany: leadFindMany },
    } as unknown as PrismaService);

  const dbRow = (id: string, over: Record<string, unknown> = {}) => ({
    user_id: id,
    unique_id: null,
    display_name: `n-${id}`,
    role: 'MENTOR',
    total: 3,
    chats: 2,
    calls: 1,
    connected: 1,
    people: 3,
    last_at: new Date('2026-12-01T00:00:00Z'),
    matches: 40,
    ...over,
  });

  beforeEach(() => {
    queryRaw.mockReset();
    userFindMany.mockReset().mockResolvedValue([]);
    leadFindMany.mockReset().mockResolvedValue([]);
  });

  it('ranks rows from 1 and reports how many people matched', async () => {
    queryRaw.mockResolvedValue([dbRow('a'), dbRow('b', { role: 'ASPIRANT' })]);
    const out = await build().mentors({ days: 30 });
    expect(out.data.map((r) => r.rank)).toEqual([1, 2]);
    expect(out.data[1].accountType).toBe('Aspirant');
    expect(out.matches).toBe(40);
    expect(out.all).toBe(false);
  });

  it('uses the website number when the account has no stored one', async () => {
    queryRaw.mockResolvedValue([dbRow('a')]);
    leadFindMany.mockResolvedValue([
      { convertedUserId: 'a', phone: '+917871181920' },
    ]);
    const out = await build().mentors({ days: 30 });
    expect(out.data[0].phone).toBe('+917871181920');
    expect(out.data[0].phoneSource).toBe('website');
  });

  it('leaves the number empty when none is held', async () => {
    queryRaw.mockResolvedValue([dbRow('a')]);
    const out = await build().aspirants({ days: 30 });
    expect(out.data[0].phone).toBeNull();
    expect(out.data[0].phoneSource).toBeNull();
  });

  it('asks for every request ever when all is set, with no date range', async () => {
    queryRaw.mockResolvedValue([]);
    const out = await build().mentors({ all: true });
    expect(out.all).toBe(true);
    expect(out.range).toBeNull();
    expect(out.matches).toBe(0);
    const q = queryRaw.mock.calls[0][0];
    expect(q.values[0]).toEqual(new Date(0));
  });

  it('echoes a custom range', async () => {
    queryRaw.mockResolvedValue([]);
    const out = await build().mentors({ from: '2026-11-01', to: '2026-11-10' });
    expect(out.range).toEqual({ from: '2026-11-01', to: '2026-11-10' });
  });

  it('does not look up numbers when nobody matched', async () => {
    queryRaw.mockResolvedValue([]);
    await build().mentors({ days: 7 });
    expect(userFindMany).not.toHaveBeenCalled();
    expect(leadFindMany).not.toHaveBeenCalled();
  });

  it('exports the list that is on screen', async () => {
    queryRaw.mockResolvedValue([dbRow('a')]);
    const csv = await build().exportMentorsCsv({ days: 30, limit: 50 });
    expect(csv.startsWith(CSV_BOM)).toBe(true);
    expect(csv.split('\n')).toHaveLength(2);
    expect(queryRaw.mock.calls[0][0].values).toContain(50);
  });
});
