import {
  BadRequestException,
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import {
  LedgerEntryType,
  Prisma,
  NotificationType,
  ReferralLinkEventKind,
  ReferralStatus,
  UserRole,
  VerificationStatus,
} from '@prisma/client';
import { Interval } from '@nestjs/schedule';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import { SettingsService } from '../settings/settings.service.js';
import {
  rupeesLabel,
  uniminutesLabel,
} from '../../common/helpers/notification-format.helper.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { WalletService } from '../wallet/wallet.service.js';
import { mentorLevel } from './pg-mentor.js';
import {
  normalizeReferralCode,
  REFERRAL_CODE_PATTERN,
} from './dto/apply-referral.dto.js';

/** Reward paid to the referrer, in minor units. Both are 5000:
 * mentor → ₹50 (paise), aspirant → 5 Uniminutes (1 Uniminute = 1000 minor). */
export const REFERRAL_REWARD_MINOR = 5000;

export type AdminReferralFilters = {
  status?: string;
  q?: string;
  role?: string;
  from?: string;
  to?: string;
};

type AdminParty = {
  id: string;
  displayName: string;
  uniqueId: string | null;
  role: UserRole;
  verificationStatus: VerificationStatus;
};

// The "www" address on purpose. uniscope.in redirects to www.uniscope.in, and
// Android and iPhone do not follow a redirect when they check that the website
// belongs to the app, so a link on the bare address would never open the app.
const REFERRAL_LINK_BASE = 'https://www.uniscope.in/r/';

export type ReferralEntryStatus =
  | 'REWARDED'
  | 'AWAITING_VERIFICATION'
  | 'ON_HOLD'
  | 'LIMIT_REACHED'
  | 'NOT_ELIGIBLE'
  | 'CANCELLED';

@Injectable()
export class ReferralsService {
  private readonly logger = new Logger(ReferralsService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly wallet: WalletService,
    private readonly notifications: NotificationsService,
    private readonly settings: SettingsService,
  ) {}

  async getMine(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: {
        uniqueId: true,
        role: true,
        createdAt: true,
        referredBy: {
          select: { code: true, referrer: { select: { displayName: true } } },
        },
        referralsMade: {
          orderBy: { createdAt: 'desc' },
          select: {
            status: true,
            createdAt: true,
            rewardedAt: true,
            rewardMinor: true,
            invitee: {
              select: {
                displayName: true,
                role: true,
                verificationStatus: true,
                // Earliest ID submission — powers the "Sent ID" step.
                verificationRequests: {
                  orderBy: { createdAt: 'asc' },
                  take: 1,
                  select: { createdAt: true },
                },
              },
            },
          },
        },
      },
    });
    if (!user) throw new NotFoundException('User not found');

    const entries = user.referralsMade.map((r) => ({
      // Only the invitee's public alias — never a real name or phone.
      alias: r.invitee.displayName,
      inviteeRole: r.invitee.role,
      joinedAt: r.createdAt.toISOString(),
      status: this.entryStatus(r.status),
      // Progress steps for the app's tracker (null = not reached yet).
      idSentAt:
        r.invitee.verificationRequests[0]?.createdAt.toISOString() ?? null,
      verified: r.invitee.verificationStatus === VerificationStatus.VERIFIED,
      rewardedAt: r.rewardedAt?.toISOString() ?? null,
      rewardMinor: r.rewardMinor,
    }));
    const rewardedCount = entries.filter((e) => e.status === 'REWARDED').length;
    const waitingCount = entries.filter(
      (e) => e.status === 'AWAITING_VERIFICATION',
    ).length;
    const enabled = await this.enabled();

    return {
      // Admin on/off switch: when paused the app hides sharing and the
      // add-code box, and says so.
      enabled,
      code: user.uniqueId,
      link: user.uniqueId ? REFERRAL_LINK_BASE + user.uniqueId : null,
      rewardMinor: REFERRAL_REWARD_MINOR,
      rewardUnit: user.role === UserRole.MENTOR ? 'RUPEES' : 'UNIMINUTES',
      invitedCount: entries.length,
      rewardedCount,
      waitingCount,
      earnedMinor: rewardedCount * REFERRAL_REWARD_MINOR,
      entries,
      applied: user.referredBy
        ? {
            code: user.referredBy.code,
            referrerName: user.referredBy.referrer.displayName,
          }
        : null,
      // A code can only be added while signing up: a mentor who has not
      // started the profile steps (no unique ID yet) and has no code. Never
      // for aspirants (invites are for mentors), never for an existing
      // account, never once a code is applied, never while paused.
      canAddCode:
        enabled &&
        user.role === UserRole.MENTOR &&
        !user.referredBy &&
        !user.uniqueId,
    };
  }

  /** Who a code belongs to — powers "Invited by …" before applying. */
  async check(userId: string, rawCode: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { role: true },
    });
    if (!user) throw new NotFoundException('User not found');
    this.assertMentor(user.role);
    const referrer = await this.resolveReferrer(userId, rawCode);
    return { code: referrer.uniqueId, referrerName: referrer.displayName };
  }

  /** Admin panel list: referrals (newest first, max 500) + totals + top
   * referrers. Filters: status, invited user's role, joined date range
   * (inclusive, YYYY-MM-DD, India time) and a name/ID search on either party. */
  async adminList(params: AdminReferralFilters) {
    const userSelect = {
      id: true,
      displayName: true,
      uniqueId: true,
      role: true,
      verificationStatus: true,
    } as const;
    const rows = await this.prisma.referral.findMany({
      where: this.adminWhere(params),
      orderBy: { createdAt: 'desc' },
      take: 500,
      include: {
        referrer: { select: userSelect },
        invitee: { select: userSelect },
      },
    });

    // The summary always covers ALL referrals, so the boxes stay put while
    // the table is filtered.
    const all = await this.prisma.referral.findMany({
      select: {
        status: true,
        createdAt: true,
        rewardMinor: true,
        referrerId: true,
        referrer: { select: { role: true, displayName: true, uniqueId: true } },
        invitee: { select: { role: true, verificationStatus: true } },
      },
    });
    const weekAgo = Date.now() - 7 * 24 * 60 * 60 * 1000;
    const invitedMentors = all.filter(
      (r) => r.invitee.role === UserRole.MENTOR,
    );
    const paidTo = (toMentors: boolean) =>
      all
        .filter(
          (r) =>
            r.status === ReferralStatus.REWARDED &&
            (r.referrer.role === UserRole.MENTOR) === toMentors,
        )
        .reduce((sum, r) => sum + (r.rewardMinor ?? 0), 0);

    const byReferrer = new Map<
      string,
      {
        id: string;
        displayName: string;
        uniqueId: string | null;
        role: UserRole;
        invited: number;
        rewarded: number;
        earnedMinor: number;
      }
    >();
    for (const r of all) {
      const e = byReferrer.get(r.referrerId) ?? {
        id: r.referrerId,
        displayName: r.referrer.displayName,
        uniqueId: r.referrer.uniqueId,
        role: r.referrer.role,
        invited: 0,
        rewarded: 0,
        earnedMinor: 0,
      };
      e.invited++;
      if (r.status === ReferralStatus.REWARDED) {
        e.rewarded++;
        e.earnedMinor += r.rewardMinor ?? 0;
      }
      byReferrer.set(r.referrerId, e);
    }
    const topReferrers = [...byReferrer.values()]
      .sort((x, y) => y.invited - x.invited || y.earnedMinor - x.earnedMinor)
      .slice(0, 5);

    // Funnel: invite page visits → store taps → sign-ups → verified → paid.
    const linkEvents = await this.prisma.referralLinkEvent.groupBy({
      by: ['kind'],
      _count: { _all: true },
    });
    const events = (k: ReferralLinkEventKind) =>
      linkEvents.find((e) => e.kind === k)?._count._all ?? 0;

    return {
      // Current admin settings, so the page can show whether Refer & Earn is
      // on and what the monthly limit is without a second request.
      settings: {
        enabled: await this.enabled(),
        monthlyLimit: await this.settings.getNumber('referralMonthlyLimit'),
      },
      funnel: {
        pageViews: events(ReferralLinkEventKind.VIEW),
        storeTaps: events(ReferralLinkEventKind.STORE_CLICK),
        signedUp: all.length,
        mentorsVerified: invitedMentors.filter(
          (r) => r.invitee.verificationStatus === VerificationStatus.VERIFIED,
        ).length,
        rewarded: all.filter((r) => r.status === ReferralStatus.REWARDED)
          .length,
      },
      summary: {
        total: all.length,
        thisWeek: all.filter((r) => r.createdAt.getTime() >= weekAgo).length,
        pending: all.filter((r) => r.status === ReferralStatus.PENDING).length,
        rewarded: all.filter((r) => r.status === ReferralStatus.REWARDED)
          .length,
        limitReached: all.filter(
          (r) => r.status === ReferralStatus.LIMIT_REACHED,
        ).length,
        notEligible: all.filter((r) => r.status === ReferralStatus.NOT_ELIGIBLE)
          .length,
        cancelled: all.filter((r) => r.status === ReferralStatus.CANCELLED)
          .length,
        mentorsInvited: invitedMentors.length,
        mentorsVerified: invitedMentors.filter(
          (r) => r.invitee.verificationStatus === VerificationStatus.VERIFIED,
        ).length,
        paidToMentorsMinor: paidTo(true),
        paidToAspirantsMinor: paidTo(false),
      },
      topReferrers,
      items: rows.map((r) => this.toAdminItem(r)),
    };
  }

  /** One referral with its full timeline, for the admin detail page. */
  async adminDetail(id: string) {
    const r = await this.prisma.referral.findUnique({
      where: { id },
      include: {
        referrer: {
          select: {
            id: true,
            displayName: true,
            uniqueId: true,
            role: true,
            verificationStatus: true,
          },
        },
        invitee: {
          select: {
            id: true,
            displayName: true,
            uniqueId: true,
            role: true,
            verificationStatus: true,
            createdAt: true,
            profile: { select: { qualification: true, stream: true } },
            verificationRequests: {
              orderBy: { createdAt: 'asc' },
              select: { createdAt: true, status: true, reviewedAt: true },
            },
          },
        },
      },
    });
    if (!r) throw new NotFoundException('Referral not found');

    const ledger = await this.prisma.ledgerEntry.findUnique({
      where: { idempotencyKey: `referral:${r.id}` },
      select: { id: true, amountMinor: true, createdAt: true },
    });

    const events: { at: string; kind: string; text: string }[] = [
      {
        at: r.invitee.createdAt.toISOString(),
        kind: 'signup',
        text: `${r.invitee.displayName} created their account`,
      },
      {
        at: r.createdAt.toISOString(),
        kind: 'code',
        text: `${r.invitee.displayName} added ${r.referrer.displayName}'s code ${r.code}`,
      },
    ];
    for (const v of r.invitee.verificationRequests) {
      events.push({
        at: v.createdAt.toISOString(),
        kind: 'id_sent',
        text: `${r.invitee.displayName} sent ID for verification`,
      });
      if (
        v.reviewedAt &&
        (v.status === VerificationStatus.VERIFIED ||
          v.status === VerificationStatus.REJECTED)
      ) {
        const ok = v.status === VerificationStatus.VERIFIED;
        events.push({
          at: v.reviewedAt.toISOString(),
          kind: ok ? 'verified' : 'rejected',
          text: ok
            ? 'Admin approved the verification'
            : 'Admin declined the verification',
        });
      }
    }
    if (ledger) {
      const amount =
        r.referrer.role === UserRole.MENTOR
          ? rupeesLabel(ledger.amountMinor)
          : uniminutesLabel(ledger.amountMinor);
      events.push({
        at: ledger.createdAt.toISOString(),
        kind: 'paid',
        text: `${amount} added to ${r.referrer.displayName}'s wallet`,
      });
    }
    if (r.nudgedAt) {
      events.push({
        at: r.nudgedAt.toISOString(),
        kind: 'nudge',
        text: `${r.invitee.displayName} was reminded to finish verification`,
      });
    }
    if (r.cancelledAt) {
      events.push({
        at: r.cancelledAt.toISOString(),
        kind: 'cancelled',
        text: `Cancelled by an admin${r.cancelNote ? `: ${r.cancelNote}` : ''}`,
      });
    }
    events.sort((x, y) => x.at.localeCompare(y.at));

    return {
      ...this.toAdminItem(r),
      // The invited mentor's degree and whether it counts as PG, so an admin
      // can see why a reward was or wasn't paid.
      inviteeDegree: r.invitee.profile?.qualification ?? null,
      inviteeLevel: mentorLevel(
        r.invitee.profile?.stream,
        r.invitee.profile?.qualification,
      ),
      ledgerEntryId: ledger?.id ?? null,
      cancelNote: r.cancelNote,
      cancelledAt: r.cancelledAt?.toISOString() ?? null,
      events,
    };
  }

  /** CSV of the filtered list (same filters as adminList, no row cap). */
  async adminCsv(params: AdminReferralFilters) {
    const rows = await this.prisma.referral.findMany({
      where: this.adminWhere(params),
      orderBy: { createdAt: 'desc' },
      include: {
        referrer: { select: { displayName: true, uniqueId: true, role: true } },
        invitee: {
          select: {
            displayName: true,
            uniqueId: true,
            role: true,
            verificationStatus: true,
          },
        },
      },
    });
    const cell = (v: string | number | null | undefined) => {
      const t = v == null ? '' : String(v);
      return /[",\n]/.test(t) ? `"${t.replace(/"/g, '""')}"` : t;
    };
    const head = [
      'joined_at',
      'status',
      'code',
      'referrer_name',
      'referrer_id',
      'referrer_role',
      'invitee_name',
      'invitee_id',
      'invitee_role',
      'invitee_verification',
      'reward',
      'rewarded_at',
    ];
    const lines = rows.map((r) =>
      [
        r.createdAt.toISOString(),
        r.status,
        r.code,
        r.referrer.displayName,
        r.referrer.uniqueId,
        r.referrer.role,
        r.invitee.displayName,
        r.invitee.uniqueId,
        r.invitee.role,
        r.invitee.verificationStatus,
        r.rewardMinor == null
          ? ''
          : r.referrer.role === UserRole.MENTOR
            ? rupeesLabel(r.rewardMinor)
            : uniminutesLabel(r.rewardMinor),
        r.rewardedAt?.toISOString() ?? '',
      ]
        .map(cell)
        .join(','),
    );
    return [head.join(','), ...lines].join('\n');
  }

  private adminWhere(params: AdminReferralFilters): Prisma.ReferralWhereInput {
    const status = (Object.values(ReferralStatus) as string[]).includes(
      params.status ?? '',
    )
      ? (params.status as ReferralStatus)
      : undefined;
    const role =
      params.role === UserRole.MENTOR || params.role === UserRole.ASPIRANT
        ? (params.role as UserRole)
        : undefined;
    const day = (v?: string) =>
      v && /^\d{4}-\d{2}-\d{2}$/.test(v) ? v : undefined;
    const from = day(params.from);
    const to = day(params.to);
    const q = params.q?.trim();
    const party: Prisma.UserWhereInput | undefined = q
      ? {
          OR: [
            { displayName: { contains: q, mode: 'insensitive' } },
            { uniqueId: { contains: q.toUpperCase() } },
          ],
        }
      : undefined;
    return {
      ...(status ? { status } : {}),
      ...(role ? { invitee: { role } } : {}),
      ...(from || to
        ? {
            createdAt: {
              ...(from ? { gte: new Date(`${from}T00:00:00+05:30`) } : {}),
              ...(to ? { lte: new Date(`${to}T23:59:59.999+05:30`) } : {}),
            },
          }
        : {}),
      ...(party
        ? { AND: [{ OR: [{ referrer: party }, { invitee: party }] }] }
        : {}),
    };
  }

  private toAdminItem(r: {
    id: string;
    code: string;
    status: ReferralStatus;
    rewardMinor: number | null;
    createdAt: Date;
    rewardedAt: Date | null;
    referrer: AdminParty;
    invitee: AdminParty;
  }) {
    const party = (u: AdminParty) => ({
      id: u.id,
      displayName: u.displayName,
      uniqueId: u.uniqueId,
      role: u.role,
      verificationStatus: u.verificationStatus,
    });
    return {
      id: r.id,
      code: r.code,
      status: r.status,
      rewardMinor: r.rewardMinor,
      createdAt: r.createdAt.toISOString(),
      rewardedAt: r.rewardedAt?.toISOString() ?? null,
      referrer: party(r.referrer),
      invitee: party(r.invitee),
    };
  }

  /** Public lookup for the website invite page — alias and role only. */
  async lookupPublic(rawCode: string) {
    const code = normalizeReferralCode(rawCode);
    if (!REFERRAL_CODE_PATTERN.test(code)) {
      throw new NotFoundException('Invite not found');
    }
    const referrer = await this.prisma.user.findUnique({
      where: { uniqueId: code },
      select: { displayName: true, role: true, isActive: true },
    });
    if (!referrer || !referrer.isActive || referrer.role === UserRole.ADMIN) {
      throw new NotFoundException('Invite not found');
    }
    return {
      code,
      referrerName: referrer.displayName,
      referrerRole: referrer.role,
    };
  }

  /** The admin on/off switch (Settings → "Refer & Earn on/paused"). */
  private async enabled(): Promise<boolean> {
    return (await this.settings.getNumber('referralsEnabled')) !== 0;
  }

  /** Invites are for mentors only: an aspirant (or admin) can't join with a code. */
  private assertMentor(role: UserRole): void {
    if (role !== UserRole.MENTOR) {
      throw new BadRequestException('Invite codes are for mentors only.');
    }
  }

  /**
   * The code a new mentor types at sign-up (the "Invite code" step). Only for
   * an account that has not started its profile steps: once a stream is
   * picked the account gets its own unique ID, and from then on a code can no
   * longer be added. Existing accounts never can.
   */
  async apply(userId: string, rawCode: string) {
    return this.applyCode(userId, rawCode, { requireNewAccount: true });
  }

  /**
   * The code typed on the website mentor form. The account was created a
   * moment ago in the same request, with its profile (and so its ID) already
   * filled in, so the "has not started its profile" check does not apply. The
   * caller only uses this for a brand-new account.
   */
  async applyForNewAccount(userId: string, rawCode: string) {
    return this.applyCode(userId, rawCode, { requireNewAccount: false });
  }

  private async applyCode(
    userId: string,
    rawCode: string,
    opts: { requireNewAccount: boolean },
  ) {
    if (!(await this.enabled())) {
      throw new BadRequestException(
        'Invite codes are paused right now. Please try again later.',
      );
    }
    const invitee = await this.prisma.user.findUnique({
      where: { id: userId },
      select: {
        id: true,
        role: true,
        uniqueId: true,
        createdAt: true,
        verificationStatus: true,
        referredBy: { select: { id: true } },
      },
    });
    if (!invitee) throw new NotFoundException('User not found');
    this.assertMentor(invitee.role);
    if (invitee.referredBy) {
      throw new ConflictException('You already added an invite code.');
    }
    // Only a new sign-up can use a code: an account that already has its own
    // unique ID has gone past the sign-up steps.
    if (opts.requireNewAccount && invitee.uniqueId) {
      throw new BadRequestException(
        'Invite codes can only be added when you sign up.',
      );
    }

    const referrer = await this.resolveReferrer(userId, rawCode);

    // A and B can't invite each other.
    const reverse = await this.prisma.referral.findFirst({
      where: { referrerId: userId, inviteeId: referrer.id },
      select: { id: true },
    });
    if (reverse) {
      throw new BadRequestException(
        "You can't use the code of someone you invited.",
      );
    }

    try {
      await this.prisma.referral.create({
        data: {
          referrerId: referrer.id,
          inviteeId: userId,
          code: referrer.uniqueId!,
          status: ReferralStatus.PENDING,
        },
      });
    } catch (err) {
      // inviteeId is unique — a double-tap or second device.
      if ((err as { code?: string }).code === 'P2002') {
        throw new ConflictException('You already added an invite code.');
      }
      throw err;
    }

    // Tell the referrer straight away. (At sign-up the new user hasn't
    // picked their alias yet, so this names their role, not their name.)
    const reward = this.rewardLabelFor(referrer.role);
    await this.notifySafe(referrer.id, {
      type: NotificationType.SYSTEM,
      title: 'Someone joined with your code 🎉',
      body: `A new mentor joined Uniscope with your invite code. Once they're verified, if they're a PG mentor, you'll get ${reward} and they'll get ${rupeesLabel(REFERRAL_REWARD_MINOR)} too.`,
      metadata: { kind: 'referral_joined' },
    });

    // Already-verified mentor — pay right away.
    if (invitee.verificationStatus === VerificationStatus.VERIFIED) {
      await this.rewardForVerifiedMentor(userId);
    }

    return { code: referrer.uniqueId, referrerName: referrer.displayName };
  }

  /**
   * Called when [inviteeId] becomes a VERIFIED mentor. Pays the referrer if
   * the invited mentor is a PG mentor; otherwise marks the referral
   * NOT_ELIGIBLE (no reward) and tells the referrer. Never throws — a reward
   * problem must not fail the verification itself.
   */
  async rewardForVerifiedMentor(inviteeId: string): Promise<void> {
    try {
      const referral = await this.prisma.referral.findUnique({
        where: { inviteeId },
        select: {
          id: true,
          referrerId: true,
          invitee: {
            select: {
              role: true,
              displayName: true,
              profile: { select: { qualification: true, stream: true } },
            },
          },
        },
      });
      if (!referral || referral.invitee.role !== UserRole.MENTOR) return;

      const level = mentorLevel(
        referral.invitee.profile?.stream,
        referral.invitee.profile?.qualification,
      );
      if (level === 'UNKNOWN') {
        // No degree on file: nothing to decide on. Left waiting rather than
        // refusing someone who may well be eligible.
        this.logger.warn(
          `Referral ${referral.id}: invited mentor has no degree on file — left waiting`,
        );
        return;
      }
      if (level === 'NOT_PG') {
        await this.markNotEligible(
          referral.id,
          referral.referrerId,
          referral.invitee.displayName,
        );
        return;
      }
      await this.payReferrer(
        referral.id,
        'is now a verified mentor',
        'was verified',
      );
    } catch (err) {
      this.logger.error(
        `Referral reward for invitee ${inviteeId} failed: ${err}`,
      );
    }
  }

  /** Verified, but not a PG mentor: no reward. Only from PENDING, once. */
  private async markNotEligible(
    referralId: string,
    referrerId: string,
    inviteeAlias: string,
  ): Promise<void> {
    const changed = await this.prisma.referral.updateMany({
      where: { id: referralId, status: ReferralStatus.PENDING },
      data: { status: ReferralStatus.NOT_ELIGIBLE },
    });
    if (changed.count !== 1) return;
    this.logger.log(
      `Referral ${referralId}: invited mentor is not PG — not paid`,
    );
    await this.notifySafe(referrerId, {
      type: NotificationType.SYSTEM,
      title: 'No reward for this invite',
      body: `${inviteeAlias}, who you invited, is verified but is not a PG mentor, so there is no reward for this one. Only PG mentors earn a reward.`,
      metadata: { kind: 'referral_not_eligible' },
    });
  }

  /**
   * Pays the referrer for one referral, exactly once. Only from PENDING or
   * ON_HOLD — never a cancelled, capped or already-paid referral. Honours
   * the monthly limit: over it, the referral is marked LIMIT_REACHED and
   * nothing is paid. The ledger idempotency key makes a retry a no-op.
   */
  private async payReferrer(
    referralId: string,
    whatHappened: string,
    ledgerReason: string,
  ): Promise<void> {
    const referral = await this.prisma.referral.findUnique({
      where: { id: referralId },
      include: {
        invitee: {
          select: { displayName: true, wallet: { select: { id: true } } },
        },
        referrer: {
          select: {
            id: true,
            role: true,
            isActive: true,
            wallet: { select: { id: true } },
          },
        },
      },
    });
    if (
      !referral ||
      (referral.status !== ReferralStatus.PENDING &&
        referral.status !== ReferralStatus.ON_HOLD)
    ) {
      return;
    }
    if (!referral.referrer.isActive || !referral.referrer.wallet) {
      this.logger.warn(
        `Referral ${referral.id}: referrer inactive or has no wallet — reward left pending`,
      );
      return;
    }

    const limit = await this.settings.getNumber('referralMonthlyLimit');
    if (limit > 0) {
      const paidThisMonth = await this.prisma.referral.count({
        where: {
          referrerId: referral.referrer.id,
          status: ReferralStatus.REWARDED,
          rewardedAt: { gte: this.startOfMonthIst() },
        },
      });
      if (paidThisMonth >= limit) {
        await this.prisma.referral.update({
          where: { id: referral.id },
          data: { status: ReferralStatus.LIMIT_REACHED },
        });
        this.logger.log(
          `Referral ${referral.id}: monthly limit (${limit}) reached — not paid`,
        );
        return;
      }
    }

    const amount = REFERRAL_REWARD_MINOR;
    const credited = await this.wallet.applyLedgerEntry({
      walletId: referral.referrer.wallet.id,
      type: LedgerEntryType.REFERRAL_REWARD,
      amountMinor: amount,
      idempotencyKey: `referral:${referral.id}`,
      note: `Referral reward: ${referral.invitee.displayName} ${ledgerReason}`,
    });

    // The invited mentor gets the same amount (both get Rs 50). Paid before the
    // referral is marked REWARDED, and with its own idempotency key, so a retry
    // after a failure here pays whoever is still owed and nobody twice.
    let inviteeCredited = false;
    if (referral.invitee.wallet) {
      inviteeCredited = await this.wallet.applyLedgerEntry({
        walletId: referral.invitee.wallet.id,
        type: LedgerEntryType.REFERRAL_REWARD,
        amountMinor: amount,
        idempotencyKey: `referral-invitee:${referral.id}`,
        note: 'Welcome bonus: you joined with an invite code',
      });
    } else {
      this.logger.warn(
        `Referral ${referral.id}: invited mentor has no wallet — welcome bonus not paid`,
      );
    }

    await this.prisma.referral.update({
      where: { id: referral.id },
      data: {
        status: ReferralStatus.REWARDED,
        rewardMinor: amount,
        rewardedAt: new Date(),
      },
    });
    if (inviteeCredited) {
      await this.notifySafe(referral.inviteeId, {
        type: NotificationType.PAYMENT,
        title: 'Welcome bonus',
        body: `${rupeesLabel(amount)} added to your wallet for joining Uniscope with an invite code.`,
        metadata: { kind: 'referral_welcome_bonus' },
      });
    }
    if (credited) {
      await this.notifySafe(referral.referrer.id, {
        type: NotificationType.PAYMENT,
        title: 'Referral reward',
        body: `${this.rewardLabelFor(referral.referrer.role)} added to your wallet. ${referral.invitee.displayName}, who you invited, ${whatHappened}.`,
        metadata: { kind: 'referral_reward' },
      });
    }
  }

  /** Called when [inviteeId] submits their college ID: tells the referrer
   * (once) that their reward is getting close. Never throws. */
  async notifyIdSent(inviteeId: string): Promise<void> {
    try {
      const referral = await this.prisma.referral.findUnique({
        where: { inviteeId },
        include: {
          invitee: { select: { displayName: true, role: true } },
          referrer: { select: { id: true, role: true } },
        },
      });
      if (
        !referral ||
        referral.status !== ReferralStatus.PENDING ||
        referral.invitee.role !== UserRole.MENTOR
      ) {
        return;
      }
      // Claim first so a resubmission (or two instances) can't double-send.
      const claimed = await this.prisma.referral.updateMany({
        where: { id: referral.id, idSentNotifiedAt: null },
        data: { idSentNotifiedAt: new Date() },
      });
      if (claimed.count !== 1) return;
      await this.notifySafe(referral.referrer.id, {
        type: NotificationType.SYSTEM,
        title: 'Your reward is close',
        body: `${referral.invitee.displayName}, who you invited, sent their college ID. Once they're verified, if they're a PG mentor, you'll get ${this.rewardLabelFor(referral.referrer.role)} and they'll get ${rupeesLabel(REFERRAL_REWARD_MINOR)} too.`,
        metadata: { kind: 'referral_id_sent' },
      });
    } catch (err) {
      this.logger.warn(
        `Referral ID-sent alert for ${inviteeId} failed: ${err}`,
      );
    }
  }

  /**
   * Every 10 minutes: remind invited mentors who haven't sent their ID
   * after N days (once each).
   */
  @Interval(10 * 60 * 1000)
  async sweep(): Promise<void> {
    try {
      await this.nudgeInvitedMentors();
    } catch (err) {
      this.logger.error(`Referral sweep failed: ${err}`);
    }
  }

  async nudgeInvitedMentors(): Promise<number> {
    const days = await this.settings.getNumber('referralNudgeDays');
    const before = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
    const due = await this.prisma.referral.findMany({
      where: {
        status: ReferralStatus.PENDING,
        nudgedAt: null,
        createdAt: { lte: before },
        invitee: {
          role: UserRole.MENTOR,
          verificationStatus: VerificationStatus.DRAFT,
        },
      },
      select: { id: true, inviteeId: true },
      take: 200,
    });
    let sent = 0;
    for (const r of due) {
      const claimed = await this.prisma.referral.updateMany({
        where: { id: r.id, nudgedAt: null },
        data: { nudgedAt: new Date() },
      });
      if (claimed.count !== 1) continue;
      sent++;
      await this.notifySafe(r.inviteeId, {
        type: NotificationType.VERIFICATION,
        title: 'Finish your verification',
        body: 'Send your college ID to get verified and start earning as a mentor on Uniscope.',
        metadata: { kind: 'referral_nudge' },
      });
    }
    return sent;
  }

  /**
   * Admin: cancel a referral (fraud, duplicate account…). A paid reward is
   * taken back with an ADJUSTMENT entry, and the referrer is told.
   */
  async adminCancel(id: string, adminId: string, note: string) {
    const referral = await this.prisma.referral.findUnique({
      where: { id },
      include: {
        referrer: {
          select: { id: true, role: true, wallet: { select: { id: true } } },
        },
        invitee: { select: { wallet: { select: { id: true } } } },
      },
    });
    if (!referral) throw new NotFoundException('Referral not found');
    if (referral.status === ReferralStatus.CANCELLED) {
      throw new ConflictException('This referral is already cancelled.');
    }
    const reason = note.trim();
    if (reason.length < 3) {
      throw new BadRequestException('Add a short reason for cancelling.');
    }

    let reversed = false;
    if (
      referral.status === ReferralStatus.REWARDED &&
      referral.rewardMinor &&
      referral.referrer.wallet
    ) {
      reversed = await this.wallet.applyLedgerEntry({
        walletId: referral.referrer.wallet.id,
        type: LedgerEntryType.ADJUSTMENT,
        amountMinor: -referral.rewardMinor,
        idempotencyKey: `referral-reversal:${referral.id}`,
        note: `Referral reward reversed by admin: ${reason}`,
      });
    }
    // The invited mentor's welcome bonus is taken back too, if it was paid.
    let inviteeReversed = false;
    if (
      referral.status === ReferralStatus.REWARDED &&
      referral.invitee.wallet
    ) {
      const bonus = await this.prisma.ledgerEntry.findUnique({
        where: { idempotencyKey: `referral-invitee:${referral.id}` },
        select: { amountMinor: true },
      });
      if (bonus) {
        inviteeReversed = await this.wallet.applyLedgerEntry({
          walletId: referral.invitee.wallet.id,
          type: LedgerEntryType.ADJUSTMENT,
          amountMinor: -bonus.amountMinor,
          idempotencyKey: `referral-invitee-reversal:${referral.id}`,
          note: `Welcome bonus reversed by admin: ${reason}`,
        });
      }
    }
    await this.prisma.referral.update({
      where: { id },
      data: {
        status: ReferralStatus.CANCELLED,
        cancelledAt: new Date(),
        cancelledBy: adminId,
        cancelNote: reason.slice(0, 500),
      },
    });
    if (reversed) {
      await this.notifySafe(referral.referrer.id, {
        type: NotificationType.PAYMENT,
        title: 'Referral reward reversed',
        body: `${this.rewardLabelFor(referral.referrer.role, referral.rewardMinor!)} was removed from your wallet because a referral didn't meet the rules. Contact support if you think this is a mistake.`,
        metadata: { kind: 'referral_reversed' },
      });
    }
    if (inviteeReversed) {
      await this.notifySafe(referral.inviteeId, {
        type: NotificationType.PAYMENT,
        title: 'Welcome bonus reversed',
        body: `${rupeesLabel(REFERRAL_REWARD_MINOR)} was removed from your wallet because a referral didn't meet the rules. Contact support if you think this is a mistake.`,
        metadata: { kind: 'referral_welcome_bonus_reversed' },
      });
    }
    return this.adminDetail(id);
  }

  /** Public funnel counter for the website invite page (no personal data). */
  async trackLinkEvent(rawCode: string, kind: string, platform?: string) {
    const code = normalizeReferralCode(rawCode);
    if (!REFERRAL_CODE_PATTERN.test(code)) return { ok: false };
    const k =
      kind === 'STORE_CLICK'
        ? ReferralLinkEventKind.STORE_CLICK
        : ReferralLinkEventKind.VIEW;
    const p = ['android', 'ios', 'other'].includes(platform ?? '')
      ? platform
      : null;
    await this.prisma.referralLinkEvent.create({
      data: { code, kind: k, platform: p },
    });
    return { ok: true };
  }

  private rewardLabelFor(
    role: UserRole,
    minor = REFERRAL_REWARD_MINOR,
  ): string {
    return role === UserRole.MENTOR
      ? rupeesLabel(minor)
      : uniminutesLabel(minor);
  }

  /** Sends a notification and waits for it to be saved, but never lets a
   * notification problem fail the referral action itself. */
  private async notifySafe(
    userId: string,
    n: {
      type: NotificationType;
      title: string;
      body: string;
      metadata?: Record<string, string>;
    },
  ): Promise<void> {
    try {
      await this.notifications.send({ userId, ...n });
    } catch (err) {
      this.logger.warn(`Referral notification failed: ${err}`);
    }
  }

  /** First moment of the current month in India time. */
  private startOfMonthIst(): Date {
    const ist = new Date(Date.now() + 5.5 * 60 * 60 * 1000);
    return new Date(
      Date.UTC(ist.getUTCFullYear(), ist.getUTCMonth(), 1) -
        5.5 * 60 * 60 * 1000,
    );
  }

  private async resolveReferrer(userId: string, rawCode: string) {
    const code = normalizeReferralCode(rawCode);
    if (!REFERRAL_CODE_PATTERN.test(code)) {
      throw new BadRequestException(
        "That doesn't look like a Uniscope code. It's 12 characters, like M11260000001.",
      );
    }
    const referrer = await this.prisma.user.findUnique({
      where: { uniqueId: code },
      select: {
        id: true,
        uniqueId: true,
        displayName: true,
        role: true,
        isActive: true,
      },
    });
    if (!referrer || !referrer.isActive || referrer.role === UserRole.ADMIN) {
      throw new NotFoundException(
        'No one has that code. Check it and try again.',
      );
    }
    if (referrer.id === userId) {
      throw new BadRequestException("You can't use your own code.");
    }
    return referrer;
  }

  private entryStatus(status: ReferralStatus): ReferralEntryStatus {
    switch (status) {
      case ReferralStatus.REWARDED:
        return 'REWARDED';
      case ReferralStatus.PENDING:
        return 'AWAITING_VERIFICATION';
      case ReferralStatus.ON_HOLD:
        return 'ON_HOLD';
      case ReferralStatus.LIMIT_REACHED:
        return 'LIMIT_REACHED';
      case ReferralStatus.NOT_ELIGIBLE:
        return 'NOT_ELIGIBLE';
      case ReferralStatus.CANCELLED:
        return 'CANCELLED';
    }
  }
}
