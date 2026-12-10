import { randomUUID } from 'node:crypto';
import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import {
  Prisma,
  ReportTargetType,
  User,
  UserRole,
  VerificationStatus,
} from '@prisma/client';
import { adminOrderBy } from '../../common/helpers/admin-sort.helper.js';
import {
  firstFreeDisplayName,
  nthDisplayName,
} from '../../common/helpers/display-name.helper.js';
import { generatePseudonym } from '../../common/helpers/pseudonym.helper.js';
import {
  decryptFieldSafe,
  encryptField,
  encryptRealName,
} from '../../common/helpers/profile-encryption.helper.js';
import {
  bucketKeyFor,
  buildUniqueId,
  streamCodeFor,
} from '../../common/helpers/unique-id.helper.js';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import { AvatarConfig } from '../avatar/avatar.constants.js';
import { AvatarService } from '../avatar/avatar.service.js';
import { profileLevelWhere } from '../universities/college-people.helper.js';
import type { OnboardingFields } from './user-response.js';
import { AdminUpdateUserDto } from './dto/admin-update-user.dto.js';
import { ListStoppedMentorsDto } from './dto/list-stopped-mentors.dto.js';
import { ListUsersDto } from './dto/list-users.dto.js';
import { SetBannedDto } from './dto/set-banned.dto.js';
import { UpdateProfileDto } from './dto/update-profile.dto.js';
import { UpdateRoleDto } from './dto/update-role.dto.js';
import {
  STOPPED_MENTOR_SELECT,
  STOPPED_MENTOR_WHERE,
  stoppedMentorsCsv,
  toStoppedMentor,
  type StoppedMentorResponse,
  type StoppedMentorRow,
} from './stopped-mentors.js';

const ALLOWED_ROLE_TRANSITIONS: Record<UserRole, UserRole[]> = {
  [UserRole.ASPIRANT]: [UserRole.MENTOR],
  [UserRole.MENTOR]: [],
  [UserRole.ADMIN]: [],
};

const ADMIN_DEFAULT_LIMIT = 20;
const ADMIN_MAX_LIMIT = 50;
const STOPPED_DEFAULT_LIMIT = 100;
const STOPPED_MAX_LIMIT = 200;

/** Self-deleted accounts can be reactivated by simply logging back in, but
 * only within this window of the deletion — matches the mobile delete
 * dialog's copy. Past this, findOrCreateByPhoneHash refuses to reactivate. */
const ACCOUNT_REACTIVATION_WINDOW_DAYS = 60;

@Injectable()
export class UsersService {
  private readonly logger = new Logger(UsersService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly avatarService: AvatarService,
  ) {}

  async findOrCreateByPhoneHash(
    phoneHash: string,
  ): Promise<{ user: User; isNewUser: boolean }> {
    const existing = await this.prisma.user.findUnique({
      where: { phoneHash },
    });

    if (existing?.deletedAt) {
      const daysSinceDeletion =
        (Date.now() - existing.deletedAt.getTime()) / (1000 * 60 * 60 * 24);
      if (daysSinceDeletion > ACCOUNT_REACTIVATION_WINDOW_DAYS) {
        throw new ForbiddenException(
          `This account was deleted more than ${ACCOUNT_REACTIVATION_WINDOW_DAYS} days ago and can no longer be reactivated. Contact support if you need help.`,
        );
      }
    }

    if (existing) {
      // A soft-deleted account (see deleteMe) is reactivated by its owner
      // simply proving phone ownership again via OTP, within
      // ACCOUNT_REACTIVATION_WINDOW_DAYS of deletion — matches the app's
      // existing non-destructive data model (ban/unban) rather than
      // permanently burning the phone number. Does NOT touch isBanned:
      // a banned user re-verifying OTP still gets a token here, but
      // JwtStrategy's per-request check keeps rejecting them until an
      // admin unbans, same as today.
      const reactivating = existing.deletedAt !== null;
      const updated = await this.prisma.user.update({
        where: { id: existing.id },
        data: {
          lastActiveAt: new Date(),
          ...(reactivating && { deletedAt: null, isActive: true }),
        },
      });
      return { user: updated, isNewUser: false };
    }

    const user = await this.createUserWithUniquePseudonym(phoneHash);

    await this.generateAvatarBestEffort(user.id);

    return { user, isNewUser: true };
  }

  /** Give every new user an illustrated avatar immediately, so nobody ever
   * sees a blank or initials placeholder. Deliberately non-fatal: avatar
   * rendering hits Supabase Storage, and a storage blip must never block
   * someone from signing in — they just get no avatar until they open the
   * customiser. Shared by every account-creation path (OTP signup, and
   * provisionAccountFromLead below). */
  private async generateAvatarBestEffort(
    userId: string,
    gender?: string | null,
  ): Promise<void> {
    try {
      const config = this.avatarService.randomConfig(gender);
      await this.avatarService.renderAndStore(userId, config);
      await this.prisma.userProfile.update({
        where: { userId },
        data: { avatarKey: JSON.stringify(config) },
      });
    } catch (err) {
      // Non-fatal, but must not be invisible: a persistently failing
      // renderer would silently leave every new user without an avatar.
      this.logger.error(
        `Failed to generate avatar for new user ${userId}`,
        err instanceof Error ? err.stack : String(err),
      );
    }
  }

  /**
   * Creates a real account from a website enrollment-lead submission (see
   * EnrollmentsService), so verifying OTP on the same phone later
   * (AuthService.verifyOtp -> findOrCreateByPhoneHash, same phoneHash
   * derivation) logs straight into an already fully set-up account instead
   * of a blank one that still needs the onboarding wizard.
   *
   * Deliberately conservative: for an existing account, this only ever
   * applies the one already-legitimate role transition the app itself
   * allows self-service (ASPIRANT -> MENTOR, see ALLOWED_ROLE_TRANSITIONS)
   * -- someone who already has an Aspirant account (e.g. from using the
   * app first) and then registers as a Mentor on the website gets promoted
   * and their submitted mentor profile applied, exactly as if they'd used
   * the app's own role-switch. This was a real gap found live: before this,
   * that case silently did nothing at all -- no role change, no profile
   * update, and (since verification only ever fires for an existing
   * role===MENTOR) no VerificationRequest either, even with a resolved
   * college and uploaded document already attached to the lead. Every
   * OTHER existing-account case (already MENTOR, still ASPIRANT registering
   * again as ASPIRANT, or the disallowed MENTOR->ASPIRANT direction) is
   * still a no-op that just returns the existing user untouched, so a
   * web-form resubmission can never clobber real account data outside this
   * one confirmed, deliberate exception.
   */
  async provisionAccountFromLead(params: {
    phoneHash: string;
    role: UserRole;
    displayName?: string;
    realName?: string;
    profile: Prisma.UserProfileUncheckedCreateWithoutUserInput;
  }): Promise<{ user: User; isNewUser: boolean }> {
    const existing = await this.prisma.user.findUnique({
      where: { phoneHash: params.phoneHash },
    });
    if (existing) {
      if (
        params.role === UserRole.MENTOR &&
        existing.role === UserRole.ASPIRANT &&
        (ALLOWED_ROLE_TRANSITIONS[existing.role] ?? []).includes(
          UserRole.MENTOR,
        )
      ) {
        const wanted = params.displayName?.trim();
        let promoted: User | undefined;
        for (let attempt = 0; !promoted; attempt++) {
          const displayName = wanted
            ? await this.resolveFreeDisplayName(wanted, existing.id)
            : undefined;
          try {
            [promoted] = await this.prisma.$transaction([
              this.prisma.user.update({
                where: { id: existing.id },
                data: {
                  role: UserRole.MENTOR,
                  ...(displayName && { displayName }),
                },
              }),
              this.prisma.userProfile.update({
                where: { userId: existing.id },
                data: {
                  ...params.profile,
                  ...(params.realName?.trim() && {
                    realNameEncrypted: encryptRealName(params.realName.trim()),
                  }),
                },
              }),
            ]);
          } catch (err) {
            // Someone took the same name between the check and the write:
            // pick again. Anything else is a real error.
            if (!this.isDisplayNameViolation(err) || attempt >= 4) throw err;
          }
        }
        return { user: promoted, isNewUser: false };
      }
      return { user: existing, isNewUser: false };
    }

    // A website sign-up must never be lost because the alias they typed is
    // already used (names are unique, ignoring case): they get the next free
    // one ("John" -> "John1" -> "John2" ...) and are told about it.
    const wanted = params.displayName?.trim();
    let user: User | undefined;
    for (let attempt = 0; !user; attempt++) {
      const displayName = wanted
        ? await this.resolveFreeDisplayName(wanted)
        : generatePseudonym();
      try {
        user = await this.prisma.user.create({
          data: {
            phoneHash: params.phoneHash,
            displayName,
            role: params.role,
            lastActiveAt: new Date(),
            profile: {
              create: {
                ...params.profile,
                ...(params.realName?.trim() && {
                  realNameEncrypted: encryptRealName(params.realName.trim()),
                }),
              },
            },
            wallet: { create: {} },
          },
        });
      } catch (err) {
        // Someone took the same name between the check and the write: pick
        // again. Anything else (including a clash on the phone) is a real error.
        if (!this.isDisplayNameViolation(err) || attempt >= 4) throw err;
      }
    }

    await this.generateAvatarBestEffort(user.id, params.profile.gender);

    return { user, isNewUser: true };
  }

  async findById(userId: string) {
    return this.prisma.user.findUnique({
      where: { id: userId },
      include: { profile: { include: { university: true } } },
    });
  }

  /** Assigns User.uniqueId the first time it's needed — called from the
   * self-service GET/PATCH /users/me paths only (never for viewing someone
   * else's profile), so this write side effect is confined to a user acting
   * on their own account. A no-op once uniqueId is already set, so it's
   * safe to call on every request. Requires profile.stream to be known;
   * returns the user unchanged (uniqueId still null) if it isn't yet —
   * the aspirant/mentor onboarding wizard always sets stream, so this
   * resolves itself the moment onboarding completes.
   *
   * The sequence number is claimed with a single atomic
   * INSERT ... ON CONFLICT DO UPDATE ... RETURNING against
   * IdSequenceCounter, so two concurrent requests (extremely unlikely for
   * the same user, but cheap to guard) can never be handed the same
   * number. */
  async ensureUniqueId(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { profile: { include: { university: true } } },
    });
    // Matches findById's contract (null, not a throw) so callers like
    // UsersController.getMe can turn a missing user into a clean 404.
    if (!user) return null;
    if (
      user.uniqueId ||
      !user.profile?.stream ||
      user.role === UserRole.ADMIN
    ) {
      return user;
    }

    const prefix = user.role === UserRole.MENTOR ? 'M' : 'A';
    const streamCode = streamCodeFor(user.profile.stream);
    // Enrolment date is "now" — a uniqueId is assigned the moment
    // profile.stream first becomes known, which is the natural enrolment
    // moment for this purpose. The bucket (and so the daily sequence) is
    // scoped to this exact day, so it resets to 1 every new day per stream
    // instead of running across the stream's entire history.
    const enrolledAt = new Date();
    const bucketKey = bucketKeyFor(prefix, streamCode, enrolledAt);

    const rows = await this.prisma.$queryRaw<{ assigned: number }[]>`
      INSERT INTO id_sequence_counters (bucket_key, next_value)
      VALUES (${bucketKey}, 2)
      ON CONFLICT (bucket_key)
      DO UPDATE SET next_value = id_sequence_counters.next_value + 1
      RETURNING next_value - 1 AS assigned
    `;
    const uniqueId = buildUniqueId(
      prefix,
      streamCode,
      enrolledAt,
      rows[0].assigned,
    );

    try {
      return await this.prisma.user.update({
        where: { id: userId },
        data: { uniqueId },
        include: { profile: { include: { university: true } } },
      });
    } catch (err) {
      // The counter is atomic, so a real collision here would mean a
      // uniqueId got hand-edited outside this code path — vanishingly
      // unlikely. Don't fail the profile read/update over it; the user
      // just tries again on their next request.
      if (this.isUniqueConstraintViolation(err)) return user;
      throw err;
    }
  }

  /** Derives the public avatar URL from a loaded user+profile row.
   * Public so controllers can decorate their response projections. */
  avatarUrlFor(row: {
    id: string;
    profile?: { avatarKey: string | null; updatedAt: Date } | null;
  }): string | null {
    if (!row.profile) return null;
    return this.avatarService.publicUrl(
      row.id,
      row.profile.avatarKey,
      row.profile.updatedAt,
    );
  }

  /** Current avatar config, or a fresh random one if the user has none
   * (e.g. signup-time rendering failed) so the customiser always opens
   * with something valid selected. */
  async getAvatarConfig(userId: string): Promise<AvatarConfig> {
    const profile = await this.prisma.userProfile.findUniqueOrThrow({
      where: { userId },
      select: { avatarKey: true },
    });
    if (!profile.avatarKey) return this.avatarService.configForUser(userId);
    try {
      return this.avatarService.validateConfig(JSON.parse(profile.avatarKey));
    } catch {
      // Stored config predates a catalogue change, or is corrupt — fall
      // back rather than 500 on the customiser.
      return this.avatarService.randomConfig();
    }
  }

  /** Re-renders and re-uploads, then persists the config. The stored SVG
   * path is stable per user, so the client busts its cache via the `v`
   * query param on avatarUrl (derived from profile.updatedAt). */
  async updateAvatar(
    userId: string,
    rawConfig: unknown,
  ): Promise<AvatarConfig> {
    const config = this.avatarService.validateConfig(rawConfig);
    await this.avatarService.renderAndStore(userId, config);
    await this.prisma.userProfile.update({
      where: { userId },
      data: { avatarKey: JSON.stringify(config) },
    });
    return config;
  }

  async updateRole(userId: string, dto: UpdateRoleDto): Promise<User> {
    const user = await this.prisma.user.findUniqueOrThrow({
      where: { id: userId },
    });

    const allowed = ALLOWED_ROLE_TRANSITIONS[user.role] ?? [];
    if (!allowed.includes(dto.role)) {
      throw new BadRequestException(
        `Cannot transition from ${user.role} to ${dto.role}`,
      );
    }

    return this.prisma.user.update({
      where: { id: userId },
      data: { role: dto.role },
    });
  }

  /** Live check for the mentor wizard's "Alias" field as the user types.
   * Backed by a real DB-level constraint now (a case-insensitive unique
   * index on lower(display_name) — see the
   * unique_display_name_case_insensitive migration), so this is a fast
   * pre-check for UX only; the actual guarantee is enforced at save time
   * in updateProfile via the DB constraint + a friendly ConflictException
   * on P2002. Case-insensitive so "Riya_NIT" and "riya_nit" collide. */
  async isDisplayNameAvailable(
    displayName: string,
    excludingUserId?: string,
  ): Promise<boolean> {
    const existing = await this.prisma.user.findFirst({
      where: {
        displayName: { equals: displayName, mode: 'insensitive' },
        ...(excludingUserId && { id: { not: excludingUserId } }),
      },
      select: { id: true },
    });
    return existing === null;
  }

  /** Every new user gets an auto-generated pseudonym (see
   * pseudonym.helper.ts) — collisions are now rejected at the DB level
   * (case-insensitive unique index), so retry with a freshly rolled name
   * on the rare P2002 instead of letting signup fail outright. */
  private async createUserWithUniquePseudonym(
    phoneHash: string,
    attempt = 0,
  ): Promise<User> {
    try {
      return await this.prisma.user.create({
        data: {
          phoneHash,
          displayName: generatePseudonym(),
          role: UserRole.ASPIRANT,
          lastActiveAt: new Date(),
          profile: { create: {} },
          wallet: { create: {} },
        },
      });
    } catch (err) {
      if (this.isUniqueConstraintViolation(err) && attempt < 5) {
        return this.createUserWithUniquePseudonym(phoneHash, attempt + 1);
      }
      throw err;
    }
  }

  /** The first name that is free, starting with `desired` itself and then
   * `desired1`, `desired2` … Letter case is ignored, as the database does.
   * `excludeUserId` is the user who is about to get the name (so keeping their
   * own current name counts as free). Falls back to a generated pseudonym if
   * 200 numbered names in a row are taken. */
  private async resolveFreeDisplayName(
    desired: string,
    excludeUserId?: string,
  ): Promise<string> {
    const BATCH = 25;
    for (let batch = 0; batch < 8; batch++) {
      const candidates = Array.from({ length: BATCH }, (_, i) =>
        nthDisplayName(desired, batch * BATCH + i),
      );
      const rows = await this.prisma.user.findMany({
        where: {
          OR: candidates.map((name) => ({
            displayName: { equals: name, mode: 'insensitive' as const },
          })),
          ...(excludeUserId && { id: { not: excludeUserId } }),
        },
        select: { displayName: true },
      });
      const free = firstFreeDisplayName(
        candidates,
        rows.map((r) => r.displayName),
      );
      if (free) return free;
    }
    return generatePseudonym();
  }

  /** A unique-constraint error on the display name (not on the phone). */
  private isDisplayNameViolation(err: unknown): boolean {
    return (
      this.isUniqueConstraintViolation(err) &&
      /display_name/i.test(
        `${(err as { message?: string }).message ?? ''} ${JSON.stringify(
          (err as { meta?: unknown }).meta ?? '',
        )}`,
      )
    );
  }

  private isUniqueConstraintViolation(err: unknown): boolean {
    return (
      typeof err === 'object' &&
      err !== null &&
      'code' in err &&
      err.code === 'P2002'
    );
  }

  async updateProfile(userId: string, dto: UpdateProfileDto) {
    // Gender is captured once, during onboarding, and is not user-editable
    // afterwards (product decision — applies to aspirants and mentors
    // alike). The self-service path silently ignores a change to an
    // already-set value rather than erroring, so a client that still sends
    // the field on a later save just no-ops. Admins can still correct it
    // via PATCH /users/:id (adminUpdateUser), which doesn't run this guard.
    let applyGender = dto.gender !== undefined;
    if (applyGender) {
      const existing = await this.prisma.userProfile.findUnique({
        where: { userId },
        select: { gender: true },
      });
      if (existing?.gender) applyGender = false;
    }

    // A MENTOR's universityId is verification-linked (VerificationService.
    // review) — never let this self-service path touch it. Only fetched
    // when actually needed, same lazy pattern as the isMentorAvailable
    // block below.
    let applyUniversityId = dto.universityId !== undefined;
    if (applyUniversityId) {
      const user = await this.prisma.user.findUniqueOrThrow({
        where: { id: userId },
        select: { role: true },
      });
      if (user.role !== UserRole.ASPIRANT) applyUniversityId = false;
    }

    // The payout UPI ID is a mentor-only concept — reject it for an
    // aspirant rather than silently storing a value they can never use.
    const applyUpiId = dto.upiId !== undefined;
    if (applyUpiId) {
      const user = await this.prisma.user.findUniqueOrThrow({
        where: { id: userId },
        select: { role: true },
      });
      if (user.role !== UserRole.MENTOR) {
        throw new BadRequestException('Only mentors can set a payout UPI ID');
      }
    }

    if (dto.isMentorAvailable !== undefined) {
      const user = await this.prisma.user.findUniqueOrThrow({
        where: { id: userId },
        include: { profile: true },
      });
      if (user.role !== UserRole.MENTOR) {
        throw new BadRequestException(
          'Only mentors can set mentoring availability',
        );
      }
      // Identity verification is optional and never blocks a mentor from
      // being discoverable or chatted with (see MentorsService) — but
      // turning ON call bookability specifically requires it, since that's
      // the monetized, harder-to-reverse surface. Turning it off is always
      // allowed regardless of verification state.
      if (
        dto.isMentorAvailable &&
        user.verificationStatus !== VerificationStatus.VERIFIED
      ) {
        throw new BadRequestException(
          'Complete identity verification before accepting call bookings — you can still chat with aspirants in the meantime.',
        );
      }
      // Mentors onboarded under the college-review requirement (see
      // VerificationService.review — `mustReviewCollege`) must post a
      // review of their own college before they can accept call bookings.
      // Applies to every mentor (2026-10-05: no longer only those verified after the requirement was introduced).
      if (
        dto.isMentorAvailable &&
        !(await this.hasReviewedOwnCollege(
          userId,
          user.profile ?? { universityId: null },
        ))
      ) {
        throw new BadRequestException(
          'Add a review of your college before you can accept call bookings — it only takes a minute and helps future applicants.',
        );
      }
    }

    const profileUpdate = {
      ...(dto.bio !== undefined && { bio: dto.bio }),
      ...(dto.specialty !== undefined && { specialty: dto.specialty }),
      ...(dto.languages !== undefined && { languages: dto.languages }),
      ...(dto.availableDays !== undefined && {
        availableDays: dto.availableDays,
      }),
      // Re-stamp on every toggle so switching back on restarts the 24h
      // window (see isCallAvailable). Stamped on the off-flip too, purely so
      // the column always reflects the last deliberate change.
      ...(dto.isMentorAvailable !== undefined && {
        isMentorAvailable: dto.isMentorAvailable,
        availabilitySetAt: new Date(),
      }),
      ...(applyGender && { gender: dto.gender }),
      ...(dto.state !== undefined && { state: dto.state }),
      ...(dto.city !== undefined && { city: dto.city }),
      ...(dto.qualification !== undefined && {
        qualification: dto.qualification,
      }),
      ...(dto.specialization !== undefined && {
        specialization: dto.specialization,
      }),
      ...(dto.stream !== undefined && { stream: dto.stream }),
      ...(dto.goals !== undefined && { goals: dto.goals }),
      ...(dto.dateOfBirth !== undefined && {
        dateOfBirth: new Date(dto.dateOfBirth),
      }),
      ...(dto.courseInterested !== undefined && {
        courseInterested: dto.courseInterested,
      }),
      ...(dto.preferredLanguage !== undefined && {
        preferredLanguage: dto.preferredLanguage,
      }),
      ...(dto.preferredMentorshipTiming !== undefined && {
        preferredMentorshipTiming: dto.preferredMentorshipTiming,
      }),
      ...(dto.realName !== undefined && {
        realNameEncrypted: encryptRealName(dto.realName),
      }),
      ...(applyUpiId && {
        upiIdEncrypted: dto.upiId
          ? encryptField(dto.upiId.trim().toLowerCase())
          : null,
      }),
      ...(dto.yearOfStudy !== undefined && { yearOfStudy: dto.yearOfStudy }),
      ...(dto.graduationYear !== undefined && {
        graduationYear: dto.graduationYear,
      }),
      ...(dto.yearInfoPrivate !== undefined && {
        yearInfoPrivate: dto.yearInfoPrivate,
      }),
      ...(applyUniversityId && { universityId: dto.universityId }),
    };

    try {
      await this.prisma.user.update({
        where: { id: userId },
        data: {
          ...(dto.displayName !== undefined && {
            displayName: dto.displayName,
          }),
          ...(Object.keys(profileUpdate).length > 0 && {
            profile: { update: profileUpdate },
          }),
        },
      });
    } catch (err) {
      // The live check-display-name call the wizard makes as you type is
      // only a UX hint — this is the actual guarantee (DB-level, so a race
      // between two people checking the same free name at once still can't
      // let both through).
      if (
        dto.displayName !== undefined &&
        this.isUniqueConstraintViolation(err)
      ) {
        throw new ConflictException(
          'That name is already taken — try another.',
        );
      }
      throw err;
    }

    // If this update is what just set profile.stream (e.g. onboarding's
    // final step, or an EditProfileScreen change), this is also the
    // moment uniqueId first becomes assignable — no separate trigger
    // needed, ensureUniqueId is a no-op once already assigned. The row we
    // just updated above always exists, so a null here would mean it was
    // deleted in the instant between that update and this read.
    const updated = await this.ensureUniqueId(userId);
    if (!updated) {
      throw new NotFoundException('User not found');
    }
    return updated;
  }

  /** Whether this user has posted a `Review` of their own linked college.
   * Backs both the `isMentorAvailable` gate above and the
   * `hasReviewedOwnCollege` flag on GET /users/me. A mentor with no linked
   * `universityId` (shouldn't happen once `mustReviewCollege` is set, since
   * both are written together on verification approval) counts as "not
   * reviewed". */
  async hasReviewedOwnCollege(
    userId: string,
    profile: { universityId: string | null },
  ): Promise<boolean> {
    if (!profile.universityId) return false;
    const review = await this.prisma.review.findUnique({
      where: {
        authorId_universityId: {
          authorId: userId,
          universityId: profile.universityId,
        },
      },
      select: { id: true },
    });
    return review !== null;
  }

  /** Admin-only search/list — deliberately excludes ADMIN-role rows from
   * results (an admin managing other admins isn't a supported flow yet, and
   * silently excluding them avoids a support/admin accidentally banning
   * themselves or a colleague from this screen). */
  /** The profile-based filters of the admin Users list, as a `where` fragment
   * ({} when none is set). Level (UG/PG) is worked out from the degree. */
  private profileFilter(query: ListUsersDto): Prisma.UserWhereInput {
    const conditions: Prisma.UserProfileWhereInput[] = [];
    if (query.specialization)
      conditions.push({ specialization: query.specialization });
    if (query.stream) conditions.push({ stream: query.stream });
    if (query.qualification)
      conditions.push({ qualification: query.qualification });
    if (query.state) conditions.push({ state: query.state });
    if (query.universityId)
      conditions.push({ universityId: query.universityId });
    if (query.accepting === 'true')
      conditions.push({ isMentorAvailable: true });
    if (query.level) conditions.push(profileLevelWhere(query.level));
    return conditions.length > 0 ? { profile: { AND: conditions } } : {};
  }

  /** The values that exist among the (non-admin) users' profiles, A-Z with how
   * many people each covers — so the admin's dropdowns only offer values that
   * match someone. */
  async listFilterOptions(): Promise<{
    specializations: { name: string; users: number }[];
    qualifications: { name: string; users: number }[];
    streams: { name: string; users: number }[];
    states: { name: string; users: number }[];
  }> {
    const user = { role: { not: UserRole.ADMIN } };
    const [specializations, qualifications, streams, states] =
      await Promise.all([
        this.prisma.userProfile.groupBy({
          by: ['specialization'],
          where: { user, specialization: { not: null } },
          _count: { _all: true },
          orderBy: { specialization: 'asc' },
        }),
        this.prisma.userProfile.groupBy({
          by: ['qualification'],
          where: { user, qualification: { not: null } },
          _count: { _all: true },
          orderBy: { qualification: 'asc' },
        }),
        this.prisma.userProfile.groupBy({
          by: ['stream'],
          where: { user, stream: { not: null } },
          _count: { _all: true },
          orderBy: { stream: 'asc' },
        }),
        this.prisma.userProfile.groupBy({
          by: ['state'],
          where: { user, state: { not: null } },
          _count: { _all: true },
          orderBy: { state: 'asc' },
        }),
      ]);
    // Blank values are skipped; each option says how many people it covers.
    const options = (
      rows: { name: string | null; users: number }[],
    ): { name: string; users: number }[] =>
      rows.flatMap((r) =>
        r.name && r.name.trim() !== ''
          ? [{ name: r.name, users: r.users }]
          : [],
      );
    return {
      specializations: options(
        specializations.map((r) => ({
          name: r.specialization,
          users: r._count._all,
        })),
      ),
      qualifications: options(
        qualifications.map((r) => ({
          name: r.qualification,
          users: r._count._all,
        })),
      ),
      streams: options(
        streams.map((r) => ({ name: r.stream, users: r._count._all })),
      ),
      states: options(
        states.map((r) => ({ name: r.state, users: r._count._all })),
      ),
    };
  }

  async findAllAdmin(query: ListUsersDto): Promise<{
    data: Array<
      User & {
        profile: ({ specialization: string | null } & OnboardingFields) | null;
      }
    >;
    nextCursor: string | null;
  }> {
    const take = Math.min(query.limit ?? ADMIN_DEFAULT_LIMIT, ADMIN_MAX_LIMIT);

    const where: Prisma.UserWhereInput = {
      role: query.role ?? { not: UserRole.ADMIN },
      ...(query.verificationStatus && {
        verificationStatus: query.verificationStatus,
      }),
      ...(query.isBanned !== undefined && { isBanned: query.isBanned }),
      // One search box for what an admin looks for: a name, a specialization
      // ("community medicine"), or a college.
      ...(query.search && {
        OR: [
          { displayName: { contains: query.search, mode: 'insensitive' } },
          {
            profile: {
              specialization: { contains: query.search, mode: 'insensitive' },
            },
          },
          {
            profile: {
              university: {
                name: { contains: query.search, mode: 'insensitive' },
              },
            },
          },
        ],
      }),
      ...this.profileFilter(query),
    };

    const rows = await this.prisma.user.findMany({
      where,
      // Only what the list needs from the profile: the person's
      // specialization, plus the four onboarding columns that tell whether the
      // signup wizard was ever finished (see isProfileIncomplete).
      include: {
        profile: {
          select: {
            specialization: true,
            qualification: true,
            stream: true,
            state: true,
            city: true,
          },
        },
      },
      orderBy: adminOrderBy(query.sortBy, query.sortDir, {
        joined: 'createdAt',
        name: 'displayName',
        role: 'role',
        verification: 'verificationStatus',
      }),
      take: take + 1,
      ...(query.cursor && { cursor: { id: query.cursor }, skip: 1 }),
    });

    const hasMore = rows.length > take;
    const data = hasMore ? rows.slice(0, take) : rows;
    const nextCursor = hasMore ? data[data.length - 1].id : null;

    return { data, nextCursor };
  }

  /**
   * ADMIN: mentors who have an account but never submitted a college ID
   * (verification still Draft), newest first, each with where they stopped in
   * the app's sign-up. Feeds the "Mentors who stopped in the app" part of the
   * Account creation page. `total` is the whole list, not just this page.
   */
  async findStoppedMentors(query: ListStoppedMentorsDto): Promise<{
    data: StoppedMentorResponse[];
    nextCursor: string | null;
    total: number;
  }> {
    const take = Math.min(
      query.limit ?? STOPPED_DEFAULT_LIMIT,
      STOPPED_MAX_LIMIT,
    );
    const [rows, total] = await Promise.all([
      this.prisma.user.findMany({
        where: STOPPED_MENTOR_WHERE,
        select: STOPPED_MENTOR_SELECT,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: take + 1,
        ...(query.cursor && { cursor: { id: query.cursor }, skip: 1 }),
      }),
      this.prisma.user.count({ where: STOPPED_MENTOR_WHERE }),
    ]);

    const hasMore = rows.length > take;
    const page = hasMore ? rows.slice(0, take) : rows;
    return {
      data: await this.toStoppedMentors(page),
      nextCursor: hasMore ? page[page.length - 1].id : null,
      total,
    };
  }

  /** The same list as a CSV, whole, for follow-up outside the admin panel. */
  async exportStoppedMentorsCsv(): Promise<string> {
    const rows = await this.prisma.user.findMany({
      where: STOPPED_MENTOR_WHERE,
      select: STOPPED_MENTOR_SELECT,
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
    });
    return stoppedMentorsCsv(await this.toStoppedMentors(rows));
  }

  /** Adds what needs decrypting or another table: the real name, the number we
   * hold (or, for a website sign-up, the one they typed on the form), and
   * whether the account came from the website. */
  private async toStoppedMentors(
    rows: StoppedMentorRow[],
  ): Promise<StoppedMentorResponse[]> {
    if (rows.length === 0) return [];
    const leads = await this.prisma.enrollmentLead.findMany({
      where: { convertedUserId: { in: rows.map((r) => r.id) } },
      select: { convertedUserId: true, phone: true },
    });
    const leadPhone = new Map<string, string>();
    for (const lead of leads) {
      if (lead.convertedUserId) leadPhone.set(lead.convertedUserId, lead.phone);
    }
    return rows.map((row) =>
      toStoppedMentor(row, {
        realName: decryptFieldSafe(row.profile?.realNameEncrypted),
        phone:
          decryptFieldSafe(row.phoneEncrypted) ?? leadPhone.get(row.id) ?? null,
        fromWebsite: leadPhone.has(row.id),
      }),
    );
  }

  /**
   * Keep the user's mobile number (encrypted) so an admin can see it on their
   * profile. Called at each successful OTP login with the number just
   * verified; it only writes while the column is still empty (the number is
   * the account's identity, so it cannot differ later), which makes every
   * login after the first a cheap no-op. Never throws — a failure here (e.g.
   * the encryption key is missing) must not block anyone from logging in.
   */
  async rememberPhone(userId: string, normalisedPhone: string): Promise<void> {
    try {
      await this.prisma.user.updateMany({
        where: { id: userId, phoneEncrypted: null },
        data: { phoneEncrypted: encryptField(normalisedPhone) },
      });
    } catch (err) {
      this.logger.warn(
        `Could not store the encrypted phone for user ${userId}: ${
          err instanceof Error ? err.message : String(err)
        }`,
      );
    }
  }

  /** Admin-only full detail for one user — every onboarding field, decrypted
   * real name, wallet balance, verification history and activity counters.
   * Returns the raw row + counters; the controller projects it via
   * {@link toAdminUserDetail}. */
  async findDetailAdmin(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: {
        profile: { include: { university: true } },
        wallet: true,
        verificationRequests: {
          orderBy: { createdAt: 'desc' },
          include: {
            university: { select: { name: true } },
            reviewer: { select: { displayName: true } },
          },
        },
      },
    });
    if (!user) {
      throw new NotFoundException(`User '${userId}' not found`);
    }

    const [
      sessionsAsAspirant,
      sessionsAsMentor,
      reportsFiled,
      reportsAgainst,
      mentorReviewsReceived,
      universityReviewsWritten,
    ] = await Promise.all([
      this.prisma.session.count({ where: { aspirantId: userId } }),
      this.prisma.session.count({ where: { mentorId: userId } }),
      this.prisma.report.count({ where: { reporterId: userId } }),
      this.prisma.report.count({
        where: { targetType: ReportTargetType.USER, targetId: userId },
      }),
      this.prisma.mentorReview.count({ where: { mentorId: userId } }),
      this.prisma.review.count({ where: { authorId: userId } }),
    ]);

    // Accounts created from the website form already have their number on file
    // in plain text (that is what the form collects and the privacy policy
    // says) — show it for them until their own login stores the encrypted one.
    const lead = user.phoneEncrypted
      ? null
      : await this.prisma.enrollmentLead.findFirst({
          // An upgraded account can be linked by an aspirant and a mentor lead;
          // both carry the same number.
          where: { convertedUserId: userId },
          select: { phone: true },
        });

    return {
      user,
      leadPhone: lead?.phone ?? null,
      activity: {
        sessionsAsAspirant,
        sessionsAsMentor,
        reportsFiled,
        reportsAgainst,
        mentorReviewsReceived,
        universityReviewsWritten,
      },
    };
  }

  /**
   * ADMIN edit of any non-admin user. Writes the User-level fields
   * (displayName, role, verificationStatus) and the profile fields directly,
   * without the self-service guards `updateProfile` applies — an admin
   * setting a mentor's availability isn't gated on verification, a role
   * change isn't restricted to the ASPIRANT→MENTOR transition, etc. Returns
   * the same shape as {@link findDetailAdmin} so the panel re-renders with
   * fresh data in one round-trip.
   */
  async adminUpdateUser(userId: string, dto: AdminUpdateUserDto) {
    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) {
      throw new NotFoundException(`User '${userId}' not found`);
    }
    if (user.role === UserRole.ADMIN) {
      throw new BadRequestException(
        'Admin accounts cannot be edited from here',
      );
    }

    const profileUpdate: Prisma.UserProfileUpdateInput = {
      ...(dto.bio !== undefined && { bio: dto.bio }),
      ...(dto.specialty !== undefined && { specialty: dto.specialty }),
      ...(dto.languages !== undefined && { languages: dto.languages }),
      ...(dto.availableDays !== undefined && {
        availableDays: dto.availableDays,
      }),
      ...(dto.isMentorAvailable !== undefined && {
        isMentorAvailable: dto.isMentorAvailable,
        availabilitySetAt: new Date(),
      }),
      ...(dto.gender !== undefined && { gender: dto.gender }),
      ...(dto.state !== undefined && { state: dto.state }),
      ...(dto.city !== undefined && { city: dto.city }),
      ...(dto.qualification !== undefined && {
        qualification: dto.qualification,
      }),
      ...(dto.specialization !== undefined && {
        specialization: dto.specialization,
      }),
      ...(dto.stream !== undefined && { stream: dto.stream }),
      ...(dto.goals !== undefined && { goals: dto.goals }),
      ...(dto.dateOfBirth !== undefined && {
        dateOfBirth: dto.dateOfBirth ? new Date(dto.dateOfBirth) : null,
      }),
      ...(dto.courseInterested !== undefined && {
        courseInterested: dto.courseInterested,
      }),
      ...(dto.preferredLanguage !== undefined && {
        preferredLanguage: dto.preferredLanguage,
      }),
      ...(dto.preferredMentorshipTiming !== undefined && {
        preferredMentorshipTiming: dto.preferredMentorshipTiming,
      }),
      ...(dto.realName !== undefined && {
        realNameEncrypted: dto.realName ? encryptRealName(dto.realName) : null,
      }),
      ...(dto.upiId !== undefined && {
        upiIdEncrypted: dto.upiId
          ? encryptField(dto.upiId.trim().toLowerCase())
          : null,
      }),
      ...(dto.yearOfStudy !== undefined && { yearOfStudy: dto.yearOfStudy }),
      ...(dto.graduationYear !== undefined && {
        graduationYear: dto.graduationYear,
      }),
      ...(dto.yearInfoPrivate !== undefined && {
        yearInfoPrivate: dto.yearInfoPrivate,
      }),
      ...(dto.freeChatsRemaining !== undefined && {
        freeChatsRemaining: dto.freeChatsRemaining,
      }),
      ...(dto.freeCallSecondsRemaining !== undefined && {
        freeCallSecondsRemaining: dto.freeCallSecondsRemaining,
      }),
    };

    try {
      await this.prisma.user.update({
        where: { id: userId },
        data: {
          ...(dto.displayName !== undefined && {
            displayName: dto.displayName,
          }),
          ...(dto.role !== undefined && { role: dto.role }),
          ...(dto.verificationStatus !== undefined && {
            verificationStatus: dto.verificationStatus,
          }),
          ...(dto.isOfficial !== undefined && { isOfficial: dto.isOfficial }),
          ...(Object.keys(profileUpdate).length > 0 && {
            profile: { update: profileUpdate },
          }),
        },
      });
    } catch (err) {
      if (
        dto.displayName !== undefined &&
        this.isUniqueConstraintViolation(err)
      ) {
        throw new ConflictException('That display name is already taken.');
      }
      throw err;
    }

    return this.findDetailAdmin(userId);
  }

  /**
   * Self-service account deletion. Soft-delete only, matching the rest of
   * the app's non-destructive data model (see ban/deactivate patterns) —
   * sets deletedAt + isActive false and clears the refresh token so the
   * next `/auth/token/refresh` fails immediately; JwtStrategy.validate
   * already rejects any still-live access token for a deletedAt user on
   * its next request. Historical session/ledger rows are intentionally
   * kept for accounting/legal retention, per the privacy policy.
   */
  async deleteMe(userId: string): Promise<void> {
    await this.prisma.user.update({
      where: { id: userId },
      data: {
        isActive: false,
        deletedAt: new Date(),
        refreshTokenHash: null,
      },
    });
  }

  /**
   * ADMIN — GDPR "right to erasure". Irreversible. Unlike `deleteMe` (a
   * reversible soft delete that the owner reactivates by re-verifying their
   * phone), this scrambles `phoneHash` to a non-matching tombstone so the
   * account can never be resurrected by the login flow, and wipes every
   * personal-data field on the user + profile.
   *
   * Deliberately does NOT delete the User row or its sessions / wallet /
   * ledger / reviews — those carry financial and counterparty records that
   * must survive (the row is kept only as an anonymous stub: a tombstone
   * phoneHash, a `deleted_user_…` display name, an empty profile). It also
   * leaves chat message bodies alone — scrubbing them would destroy the
   * other party's conversation history and the moderation transcript.
   */
  async eraseUser(
    userId: string,
    adminUserId: string,
  ): Promise<{ erased: true }> {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      include: { profile: { select: { userId: true } } },
    });
    if (!user) {
      throw new NotFoundException(`User '${userId}' not found`);
    }
    if (user.role === UserRole.ADMIN) {
      throw new BadRequestException(
        'Admin accounts cannot be erased from here',
      );
    }
    if (user.phoneHash.startsWith('erased:')) {
      // Already erased — idempotent, nothing left to scrub.
      return { erased: true };
    }

    await this.prisma.$transaction(async (tx) => {
      await tx.user.update({
        where: { id: userId },
        data: {
          phoneHash: `erased:${randomUUID()}`,
          // The readable number goes too — erasure wipes personal data.
          phoneEncrypted: null,
          displayName: `deleted_user_${userId.slice(0, 8)}`,
          refreshTokenHash: null,
          isActive: false,
          isBanned: true,
          deletedAt: new Date(),
        },
      });

      if (user.profile) {
        await tx.userProfile.update({
          where: { userId },
          data: {
            realNameEncrypted: null,
            bio: null,
            avatarKey: null,
            specialty: null,
            gender: null,
            state: null,
            city: null,
            qualification: null,
            specialization: null,
            stream: null,
            dateOfBirth: null,
            courseInterested: null,
            preferredLanguage: null,
            preferredMentorshipTiming: null,
            graduationYear: null,
            yearOfStudy: null,
            goals: [],
            languages: [],
            availableDays: [],
            isMentorAvailable: false,
          },
        });
      }

      await tx.pushToken.deleteMany({ where: { userId } });
      await tx.notification.deleteMany({ where: { userId } });
      await tx.blockedUser.deleteMany({
        where: { OR: [{ blockerId: userId }, { blockedId: userId }] },
      });
      await tx.savedMentor.deleteMany({
        where: { OR: [{ aspirantId: userId }, { mentorId: userId }] },
      });
      await tx.savedUniversity.deleteMany({ where: { aspirantId: userId } });
    });

    this.logger.warn(`[gdpr] user ${userId} erased by admin ${adminUserId}`);
    return { erased: true };
  }

  async setBanned(userId: string, dto: SetBannedDto): Promise<User> {
    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) {
      throw new NotFoundException(`User '${userId}' not found`);
    }
    if (user.role === UserRole.ADMIN) {
      throw new BadRequestException('Cannot ban an admin account');
    }

    return this.prisma.user.update({
      where: { id: userId },
      data: { isBanned: dto.banned },
    });
  }

  /** ADMIN bulk ban/unban — e.g. a spam wave flagged the same batch of
   * accounts. `updateMany` silently excludes/no-ops ids that don't match
   * rather than throwing, same as every other bulk-by-id-list operation in
   * the app; ADMIN accounts are excluded from the `where` (not just
   * skipped after the fact) so this can never touch one, matching the
   * single-user `setBanned` guard above. `updated` in the response is
   * however many rows actually changed, so a stale id or an admin id
   * silently included in the batch is visible without failing the rest. */
  async bulkSetBanned(
    ids: string[],
    banned: boolean,
  ): Promise<{ updated: number }> {
    const result = await this.prisma.user.updateMany({
      where: { id: { in: ids }, role: { not: UserRole.ADMIN } },
      data: { isBanned: banned },
    });
    return { updated: result.count };
  }
}
