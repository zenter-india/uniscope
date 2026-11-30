/* eslint-disable @typescript-eslint/no-unsafe-assignment, @typescript-eslint/no-unsafe-member-access, @typescript-eslint/no-unsafe-call --
 * Inspects the arguments a jest mock was called with (Prisma where trees). */
import { MentorsService } from './mentors.service';

function build(over: { earned?: number | null; students?: string[]; chats?: number } = {}) {
  const sessionAggregate = jest.fn().mockResolvedValue({
    _count: 7,
    _sum: { billedMinutes: 480 },
  });
  const ledgerAggregate = jest.fn((args: { where: { createdAt?: unknown } }) =>
    // Lifetime = the query with no date filter.
    Promise.resolve({
      _sum: {
        amountMinor: args.where.createdAt
          ? 1000
          : 'earned' in over
            ? over.earned
            : 1250000,
      },
    }),
  );
  const sessionGroupBy = jest
    .fn()
    .mockResolvedValue((over.students ?? ['a1', 'a2', 'a3']).map((aspirantId) => ({ aspirantId })));
  const sessionCount = jest.fn().mockResolvedValue(over.chats ?? 256);
  const prisma = {
    session: {
      findMany: jest.fn().mockResolvedValue([]),
      aggregate: sessionAggregate,
      groupBy: sessionGroupBy,
      count: sessionCount,
    },
    ledgerEntry: { aggregate: ledgerAggregate },
  };
  const reviews = {
    ratingSummary: jest.fn().mockResolvedValue({ average: 4.5, count: 3 }),
  };
  const service = new MentorsService(
    prisma as never,
    reviews as never,
    {} as never,
  );
  return { service, sessionGroupBy, sessionCount };
}

describe('MentorsService.getDashboardStats — lifetime impact numbers', () => {
  it('returns total earned, students helped and chats for the share card', async () => {
    const { service } = build();
    const stats = await service.getDashboardStats('m1');
    expect(stats.totalEarningsMinor).toBe(1250000);
    expect(stats.studentsHelpedCount).toBe(3);
    expect(stats.chatsCount).toBe(256);
    // Existing numbers are unchanged.
    expect(stats.totalMinutesConsulted).toBe(480);
    expect(stats.totalSessionsCount).toBe(7);
  });

  it('counts a student once however many sessions they had, completed ones only', async () => {
    const { service, sessionGroupBy } = build();
    await service.getDashboardStats('m1');
    expect(sessionGroupBy.mock.calls[0][0]).toEqual({
      by: ['aspirantId'],
      where: { mentorId: 'm1', status: 'COMPLETED' },
    });
  });

  it('counts only chat conversations that were accepted or later', async () => {
    const { service, sessionCount } = build();
    await service.getDashboardStats('m1');
    expect(sessionCount.mock.calls[0][0].where).toEqual({
      mentorId: 'm1',
      type: 'CHAT',
      status: { in: ['ACCEPTED', 'IN_PROGRESS', 'COMPLETED'] },
    });
  });

  it('is zero for a mentor with no history', async () => {
    const { service } = build({ earned: null, students: [], chats: 0 });
    const stats = await service.getDashboardStats('m1');
    expect(stats.totalEarningsMinor).toBe(0);
    expect(stats.studentsHelpedCount).toBe(0);
    expect(stats.chatsCount).toBe(0);
  });
});
