import { ForbiddenException } from '@nestjs/common';
import {
  assertNotOfficial,
  OFFICIAL_ACCOUNT_CODE,
} from './account-official.helper.js';

type FindFirstArgs = { where: { id: { in: string[] }; isOfficial: boolean } };

/** A fake user table: the listed ids are the official accounts. */
function fakePrisma(officialIds: string[]) {
  return {
    user: {
      findFirst: jest.fn((args: FindFirstArgs) => {
        const hit = args.where.id.in.find((id) => officialIds.includes(id));
        return Promise.resolve(hit ? { id: hit } : null);
      }),
    },
  } as never;
}

describe('assertNotOfficial', () => {
  it('lets two ordinary accounts through', async () => {
    await expect(
      assertNotOfficial(fakePrisma([]), 'aspirant-1', 'mentor-1'),
    ).resolves.toBeUndefined();
  });

  it('refuses when the person starting it is the official account', async () => {
    await expect(
      assertNotOfficial(fakePrisma(['aspirant-1']), 'aspirant-1', 'mentor-1'),
    ).rejects.toBeInstanceOf(ForbiddenException);
  });

  it('refuses when the other person is the official account', async () => {
    await expect(
      assertNotOfficial(fakePrisma(['mentor-1']), 'aspirant-1', 'mentor-1'),
    ).rejects.toMatchObject({
      response: { code: OFFICIAL_ACCOUNT_CODE },
    });
  });

  it('only looks for official accounts among the ids it is given', async () => {
    const prisma = fakePrisma(['someone-else']);
    await assertNotOfficial(prisma, 'aspirant-1', 'mentor-1');
    expect(
      (prisma as unknown as { user: { findFirst: jest.Mock } }).user.findFirst,
    ).toHaveBeenCalledWith({
      where: { id: { in: ['aspirant-1', 'mentor-1'] }, isOfficial: true },
      select: { id: true },
    });
  });
});
