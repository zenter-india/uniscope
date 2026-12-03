import { LedgerEntryType, NotificationType } from '@prisma/client';
import {
  REFERRAL_REWARD_MINOR,
  ReferralsService,
} from './referrals.service.js';

// UNI-43: when an invited PG mentor is verified, BOTH people get the reward
// (Rs 50 each): the person who invited, and the new mentor (a welcome bonus).

function build(
  opts: {
    qualification?: string;
    stream?: string;
    status?: string;
    inviteeWallet?: boolean;
    credited?: boolean;
    bonusPaid?: boolean;
  } = {},
) {
  const referral = {
    id: 'r1',
    referrerId: 'ref1',
    inviteeId: 'inv1',
    status: opts.status ?? 'PENDING',
    rewardMinor: opts.status === 'REWARDED' ? REFERRAL_REWARD_MINOR : null,
    invitee: {
      role: 'MENTOR',
      displayName: 'Brave Owl',
      profile: {
        qualification: opts.qualification ?? 'MD/MS',
        stream: opts.stream ?? 'Medical',
      },
      wallet: opts.inviteeWallet === false ? null : { id: 'w-inv' },
    },
    referrer: {
      id: 'ref1',
      role: 'MENTOR',
      isActive: true,
      wallet: { id: 'w-ref' },
    },
  };
  const prisma = {
    referral: {
      findUnique: jest.fn().mockResolvedValue(referral),
      update: jest.fn().mockResolvedValue({}),
      updateMany: jest.fn().mockResolvedValue({ count: 1 }),
    },
    ledgerEntry: {
      findUnique: jest
        .fn()
        .mockResolvedValue(
          opts.bonusPaid === false ? null : { amountMinor: 5000 },
        ),
    },
  };
  const wallet = {
    applyLedgerEntry: jest.fn().mockResolvedValue(opts.credited ?? true),
  };
  const notifications = { send: jest.fn().mockResolvedValue(undefined) };
  const settings = { getNumber: jest.fn().mockResolvedValue(0) };
  const service = new ReferralsService(
    prisma as never,
    wallet as never,
    notifications as never,
    settings as never,
  );
  return { service, prisma, wallet, notifications };
}

type LedgerCall = {
  walletId: string;
  type: LedgerEntryType;
  amountMinor: number;
  idempotencyKey: string;
};

const calls = (wallet: { applyLedgerEntry: jest.Mock }): LedgerCall[] =>
  (wallet.applyLedgerEntry.mock.calls as [LedgerCall][]).map(([c]) => c);

describe('ReferralsService: reward for both', () => {
  it('pays the inviter and the invited PG mentor Rs 50 each', async () => {
    const { service, wallet, prisma } = build();
    await service.rewardForVerifiedMentor('inv1');

    const paid = calls(wallet);
    expect(paid).toHaveLength(2);
    expect(paid[0]).toMatchObject({
      walletId: 'w-ref',
      type: LedgerEntryType.REFERRAL_REWARD,
      amountMinor: 5000,
      idempotencyKey: 'referral:r1',
    });
    expect(paid[1]).toMatchObject({
      walletId: 'w-inv',
      type: LedgerEntryType.REFERRAL_REWARD,
      amountMinor: 5000,
      idempotencyKey: 'referral-invitee:r1',
    });
    // The referral is marked paid after both credits.
    expect(prisma.referral.update).toHaveBeenCalledTimes(1);
  });

  it('tells both people', async () => {
    const { service, notifications } = build();
    await service.rewardForVerifiedMentor('inv1');
    const sent = (
      notifications.send.mock.calls as [
        { userId: string; type: NotificationType; title: string },
      ][]
    ).map(([n]) => n);
    expect(sent.map((s) => s.userId).sort()).toEqual(['inv1', 'ref1']);
    expect(sent.find((s) => s.userId === 'inv1')?.title).toBe('Welcome bonus');
    expect(sent.find((s) => s.userId === 'ref1')?.title).toBe(
      'Referral reward',
    );
  });

  it('pays nobody for a mentor who is not PG', async () => {
    const { service, wallet, prisma } = build({ qualification: 'MBBS' });
    await service.rewardForVerifiedMentor('inv1');
    expect(wallet.applyLedgerEntry).not.toHaveBeenCalled();
    expect(prisma.referral.updateMany).toHaveBeenCalledTimes(1);
  });

  it('a retry that finds both already paid sends no second notice', async () => {
    // applyLedgerEntry answers false when the idempotency key was used before.
    const { service, notifications } = build({ credited: false });
    await service.rewardForVerifiedMentor('inv1');
    expect(notifications.send).not.toHaveBeenCalled();
  });

  it('still pays the inviter if the new mentor has no wallet', async () => {
    const { service, wallet } = build({ inviteeWallet: false });
    await service.rewardForVerifiedMentor('inv1');
    expect(calls(wallet).map((c) => c.walletId)).toEqual(['w-ref']);
  });

  it('cancelling a paid referral takes both rewards back', async () => {
    const { service, wallet, notifications } = build({ status: 'REWARDED' });
    jest.spyOn(service, 'adminDetail').mockResolvedValue({} as never);
    await service.adminCancel('r1', 'admin1', 'duplicate account');

    const reversed = calls(wallet);
    expect(reversed).toHaveLength(2);
    expect(reversed[0]).toMatchObject({
      walletId: 'w-ref',
      type: LedgerEntryType.ADJUSTMENT,
      amountMinor: -5000,
      idempotencyKey: 'referral-reversal:r1',
    });
    expect(reversed[1]).toMatchObject({
      walletId: 'w-inv',
      type: LedgerEntryType.ADJUSTMENT,
      amountMinor: -5000,
      idempotencyKey: 'referral-invitee-reversal:r1',
    });
    expect(notifications.send).toHaveBeenCalledTimes(2);
  });

  it('cancelling does not take back a bonus that was never paid', async () => {
    const { service, wallet } = build({ status: 'REWARDED', bonusPaid: false });
    jest.spyOn(service, 'adminDetail').mockResolvedValue({} as never);
    await service.adminCancel('r1', 'admin1', 'duplicate account');
    expect(calls(wallet).map((c) => c.walletId)).toEqual(['w-ref']);
  });
});
