import { BadRequestException, ConflictException } from '@nestjs/common';
import { ReferralsService } from './referrals.service.js';

// UNI-43: an invite code can only be added while signing up. An account that
// has gone past the profile steps (it has its own unique ID) can't add one.

const REFERRER = {
  id: 'ref1',
  uniqueId: 'M11260000001',
  displayName: 'Gentle Wolf',
  role: 'MENTOR',
  isActive: true,
};

function build(
  invitee: Partial<{
    role: string;
    uniqueId: string | null;
    referredBy: { id: string } | null;
  }> = {},
) {
  const row = {
    id: 'new1',
    role: 'MENTOR',
    uniqueId: null as string | null,
    createdAt: new Date(),
    verificationStatus: 'DRAFT',
    referredBy: null as { id: string } | null,
    ...invitee,
  };
  const prisma = {
    user: {
      // First the person adding the code (looked up by id), then the owner
      // of the code (looked up by their unique ID).
      findUnique: jest.fn((args: { where: { id?: string } }) =>
        Promise.resolve(args.where.id ? row : REFERRER),
      ),
    },
    referral: {
      findFirst: jest.fn().mockResolvedValue(null),
      create: jest.fn().mockResolvedValue({ id: 'r1' }),
    },
  };
  const notifications = { send: jest.fn().mockResolvedValue(undefined) };
  const settings = { getNumber: jest.fn().mockResolvedValue(1) };
  const service = new ReferralsService(
    prisma as never,
    {} as never,
    notifications as never,
    settings as never,
  );
  return { service, prisma };
}

describe('ReferralsService: codes only at sign-up', () => {
  it('lets a brand-new mentor (no unique ID yet) use a code', async () => {
    const { service, prisma } = build({ uniqueId: null });
    await expect(service.apply('new1', 'M11260000001')).resolves.toEqual({
      code: 'M11260000001',
      referrerName: 'Gentle Wolf',
    });
    expect(prisma.referral.create).toHaveBeenCalledTimes(1);
    const [args] = prisma.referral.create.mock.calls[0] as [{ data: unknown }];
    expect(args.data).toMatchObject({
      referrerId: 'ref1',
      inviteeId: 'new1',
    });
  });

  it('refuses a mentor who is past the sign-up steps', async () => {
    const { service, prisma } = build({ uniqueId: 'M11250000007' });
    await expect(service.apply('new1', 'M11260000001')).rejects.toThrow(
      new BadRequestException(
        'Invite codes can only be added when you sign up.',
      ),
    );
    expect(prisma.referral.create).not.toHaveBeenCalled();
  });

  it('still lets the website form add a code to the account it just made', async () => {
    // The website creates the account, fills in its profile (so it already has
    // an ID) and applies the code in one request.
    const { service, prisma } = build({ uniqueId: 'M11260000009' });
    await service.applyForNewAccount('new1', 'M11260000001');
    expect(prisma.referral.create).toHaveBeenCalledTimes(1);
  });

  it('still refuses aspirants on both paths', async () => {
    const { service, prisma } = build({ role: 'ASPIRANT' });
    await expect(service.apply('new1', 'M11260000001')).rejects.toThrow(
      BadRequestException,
    );
    await expect(
      service.applyForNewAccount('new1', 'M11260000001'),
    ).rejects.toThrow(BadRequestException);
    expect(prisma.referral.create).not.toHaveBeenCalled();
  });

  it('still says so when a code was already added', async () => {
    const { service, prisma } = build({ referredBy: { id: 'x' } });
    await expect(service.apply('new1', 'M11260000001')).rejects.toThrow(
      ConflictException,
    );
    expect(prisma.referral.create).not.toHaveBeenCalled();
  });
});
