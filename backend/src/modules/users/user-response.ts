import {
  University,
  User,
  UserProfile,
  VerificationRequest,
  Wallet,
} from '@prisma/client';
import {
  decryptFieldSafe,
  decryptRealName,
} from '../../common/helpers/profile-encryption.helper.js';
import { isCallAvailable } from '../mentors/availability.js';

/**
 * Client-safe view of a User. Built with an explicit allowlist so that
 * sensitive columns (phoneHash, refreshTokenHash) and internal bookkeeping
 * (deletedAt) are never serialized to API responses, and any future column
 * added to the User model stays private until deliberately exposed here.
 */
export interface PublicUser {
  id: string;
  displayName: string;
  /** Client-facing registration number (e.g. "A1100000001"), null until
   * profile.stream is known — see UsersService.ensureUniqueId. */
  uniqueId: string | null;
  role: User['role'];
  verificationStatus: User['verificationStatus'];
  isActive: boolean;
  isBanned: boolean;
  /** The official Uniscope account (set by an admin). */
  isOfficial: boolean;
  lastActiveAt: Date | null;
  createdAt: Date;
  updatedAt: Date;
  /** Populated only when the caller loaded the profile relation (self
   * lookups) — undefined elsewhere. */
  bio?: string | null;
  specialty?: string | null;
  languages?: string[];
  availableDays?: string[];
  isMentorAvailable?: boolean;
  /** Mentor-only — true if this mentor was verified under the
   * college-review requirement (see UserProfile.mustReviewCollege). While
   * true and they haven't yet reviewed their own `university`, the app
   * shows a "review your college" banner and the call-bookings switch is
   * blocked. Combine with GET /universities/:id/reviews/mine to know
   * whether the requirement is already met. */
  mustReviewCollege?: boolean;
  /** MENTOR-only — the mentor's saved payout UPI ID, decrypted. Null when
   * unset or if decryption fails. Only the caller's own `me` lookup carries
   * this (and the ADMIN user list); never another user's public profile. */
  upiId?: string | null;
  university?: { id: string; name: string; slug: string } | null;
  gender?: string | null;
  state?: string | null;
  city?: string | null;
  qualification?: string | null;
  specialization?: string | null;
  stream?: string | null;
  yearOfStudy?: number | null;
  graduationYear?: number | null;
  yearInfoPrivate?: boolean;
  goals?: string[];
  dateOfBirth?: string | null;
  courseInterested?: string | null;
  preferredLanguage?: string | null;
  preferredMentorshipTiming?: string | null;
  /** Public URL of the rendered avatar SVG, or null if the user has
   * none yet. Carries a cache-busting `v` param derived from the
   * profile's updatedAt. */
  avatarUrl?: string | null;
}

type UserWithProfile = User & {
  profile?: (UserProfile & { university?: University | null }) | null;
};

/**
 * Full, admin-only view of a single user — deliberately exposes far more than
 * {@link PublicUser}: every value the person entered during signup and
 * onboarding, their (decrypted) real name, wallet balance, verification
 * history and activity counters. ADMIN routes only — never a user-facing
 * projection. The raw storage keys for verification documents are still
 * withheld (admins fetch a signed URL via `/verification/:id/document-url`).
 */
export interface AdminUserDetail {
  id: string;
  displayName: string;
  /** Decrypted from `UserProfile.realNameEncrypted`. Null for aspirants (who
   * never set one) and if decryption fails (e.g. key rotated). */
  realName: string | null;
  /** The user's mobile number, decrypted from `User.phoneEncrypted` (stored
   * at login). Falls back to the plain number on the website sign-up form
   * for accounts created from one. Null until the user next logs in. */
  phone: string | null;
  role: User['role'];
  verificationStatus: User['verificationStatus'];
  /** True when onboarding was never finished — see isProfileIncomplete. */
  profileIncomplete: boolean;
  isActive: boolean;
  isBanned: boolean;
  /** The official Uniscope account (set by an admin). */
  isOfficial: boolean;
  lastActiveAt: Date | null;
  createdAt: Date;
  updatedAt: Date;
  deletedAt: Date | null;
  avatarUrl: string | null;

  profile: {
    dateOfBirth: string | null;
    gender: string | null;
    state: string | null;
    city: string | null;
    university: { id: string; name: string; slug: string } | null;
    qualification: string | null;
    stream: string | null;
    specialization: string | null;
    courseInterested: string | null;
    yearOfStudy: number | null;
    graduationYear: number | null;
    yearInfoPrivate: boolean;
    goals: string[];
    preferredLanguage: string | null;
    preferredMentorshipTiming: string | null;
    bio: string | null;
    specialty: string | null;
    languages: string[];
    availableDays: string[];
    /** MENTOR payout UPI ID, decrypted (null when unset). */
    upiId: string | null;
    /** Expiry-aware value, same as everywhere else (see isCallAvailable). */
    isMentorAvailable: boolean;
    /** Raw column — lets an admin see a toggle that has since gone stale. */
    isMentorAvailableRaw: boolean;
    availabilitySetAt: Date | null;
    pricePerMinuteMinor: number | null;
    freeChatsRemaining: number;
    freeCallSecondsRemaining: number;
    createdAt: Date;
    updatedAt: Date;
  } | null;

  wallet: { balanceMinor: number } | null;

  verificationRequests: Array<{
    id: string;
    documentType: string;
    status: string;
    reviewNote: string | null;
    reviewerName: string | null;
    universityName: string | null;
    /** So the admin can link the college name to its page. */
    universityId: string | null;
    hasDocument: boolean;
    submittedAt: Date | null;
    reviewedAt: Date | null;
    createdAt: Date;
  }>;

  activity: {
    sessionsAsAspirant: number;
    sessionsAsMentor: number;
    reportsFiled: number;
    reportsAgainst: number;
    mentorReviewsReceived: number;
    universityReviewsWritten: number;
  };
}

type AdminUserRow = User & {
  profile?: (UserProfile & { university?: University | null }) | null;
  wallet?: Wallet | null;
  verificationRequests?: Array<
    VerificationRequest & {
      university?: { name: string } | null;
      reviewer?: { displayName: string } | null;
    }
  >;
};

export function toAdminUserDetail(
  user: AdminUserRow,
  activity: AdminUserDetail['activity'],
  avatarUrl?: string | null,
  leadPhone?: string | null,
): AdminUserDetail {
  const p = user.profile ?? null;

  let realName: string | null = null;
  if (p?.realNameEncrypted) {
    try {
      realName = decryptRealName(p.realNameEncrypted);
    } catch {
      realName = null;
    }
  }

  return {
    id: user.id,
    displayName: user.displayName,
    realName,
    phone: decryptFieldSafe(user.phoneEncrypted) ?? leadPhone ?? null,
    role: user.role,
    verificationStatus: user.verificationStatus,
    isActive: user.isActive,
    isBanned: user.isBanned,
    isOfficial: user.isOfficial,
    lastActiveAt: user.lastActiveAt,
    createdAt: user.createdAt,
    updatedAt: user.updatedAt,
    deletedAt: user.deletedAt,
    avatarUrl: avatarUrl ?? null,
    profile: p
      ? {
          dateOfBirth: p.dateOfBirth?.toISOString().slice(0, 10) ?? null,
          gender: p.gender ?? null,
          state: p.state ?? null,
          city: p.city ?? null,
          university: p.university
            ? {
                id: p.university.id,
                name: p.university.name,
                slug: p.university.slug,
              }
            : null,
          qualification: p.qualification ?? null,
          stream: p.stream ?? null,
          specialization: p.specialization ?? null,
          courseInterested: p.courseInterested ?? null,
          yearOfStudy: p.yearOfStudy ?? null,
          graduationYear: p.graduationYear ?? null,
          yearInfoPrivate: p.yearInfoPrivate,
          goals: p.goals ?? [],
          preferredLanguage: p.preferredLanguage ?? null,
          preferredMentorshipTiming: p.preferredMentorshipTiming ?? null,
          bio: p.bio ?? null,
          specialty: p.specialty ?? null,
          languages: p.languages ?? [],
          availableDays: p.availableDays ?? [],
          upiId: decryptFieldSafe(p.upiIdEncrypted),
          isMentorAvailable: isCallAvailable(p),
          isMentorAvailableRaw: p.isMentorAvailable,
          availabilitySetAt: p.availabilitySetAt,
          pricePerMinuteMinor: p.pricePerMinuteMinor ?? null,
          freeChatsRemaining: p.freeChatsRemaining,
          freeCallSecondsRemaining: p.freeCallSecondsRemaining,
          createdAt: p.createdAt,
          updatedAt: p.updatedAt,
        }
      : null,
    profileIncomplete: isProfileIncomplete(p),
    wallet: user.wallet ? { balanceMinor: user.wallet.balanceMinor } : null,
    verificationRequests: (user.verificationRequests ?? []).map((r) => ({
      id: r.id,
      documentType: r.documentType,
      status: r.status,
      reviewNote: r.reviewNote,
      reviewerName: r.reviewer?.displayName ?? null,
      universityName: r.university?.name ?? null,
      universityId: r.universityId ?? null,
      hasDocument: r.documentKey !== null && r.documentKey !== '',
      submittedAt: r.submittedAt,
      reviewedAt: r.reviewedAt,
      createdAt: r.createdAt,
    })),
    activity,
  };
}

/** A row of the admin Users list: the public fields plus the person's own
 * specialization (their actual one, e.g. "Community Medicine" — not their UG/PG
 * level). Built from the list query, which loads only that one profile column,
 * so nothing else on the profile can leak into the list. */
export type AdminListUser = PublicUser & {
  specialization: string | null;
  /** True when the onboarding wizard was never finished — see
   * {@link isProfileIncomplete}. */
  profileIncomplete: boolean;
};

/** The profile columns the onboarding wizard saves together at its last step
 * (aspirant_onboarding_screen / mentor_onboarding_screen). */
export type OnboardingFields = {
  qualification?: string | null;
  stream?: string | null;
  state?: string | null;
  city?: string | null;
};

/**
 * True when the person never finished onboarding: no profile row, or none of
 * qualification / stream / state / city set. Mirrors the mobile app's own
 * check in otp_screen.dart (all four empty = the wizard was abandoned). The
 * account itself is created at OTP verification, before any of this is asked,
 * so an abandoned signup is a normal DRAFT account with an empty profile.
 */
export function isProfileIncomplete(
  profile: OnboardingFields | null | undefined,
): boolean {
  if (!profile) return true;
  return ![
    profile.qualification,
    profile.stream,
    profile.state,
    profile.city,
  ].some((v) => typeof v === 'string' && v.trim() !== '');
}

export function toAdminListUser(
  user: User & {
    profile?: ({ specialization: string | null } & OnboardingFields) | null;
  },
): AdminListUser {
  const { profile, ...rest } = user;
  return {
    ...toPublicUser(rest),
    specialization: profile?.specialization?.trim() || null,
    profileIncomplete: isProfileIncomplete(profile),
  };
}

export function toPublicUser(
  user: UserWithProfile,
  avatarUrl?: string | null,
): PublicUser {
  return {
    id: user.id,
    displayName: user.displayName,
    uniqueId: user.uniqueId,
    role: user.role,
    verificationStatus: user.verificationStatus,
    isActive: user.isActive,
    isBanned: user.isBanned,
    isOfficial: user.isOfficial,
    lastActiveAt: user.lastActiveAt,
    createdAt: user.createdAt,
    updatedAt: user.updatedAt,
    ...(user.profile !== undefined && {
      avatarUrl: avatarUrl ?? null,
      bio: user.profile?.bio ?? null,
      specialty: user.profile?.specialty ?? null,
      languages: user.profile?.languages ?? [],
      availableDays: user.profile?.availableDays ?? [],
      // Deliberately the expiry-aware value, not the raw column: the mentor's
      // own switch must read the same as what students see, or they'd believe
      // they're bookable while the listing says otherwise.
      isMentorAvailable: isCallAvailable(user.profile),
      mustReviewCollege: user.profile?.mustReviewCollege ?? false,
      upiId: decryptFieldSafe(user.profile?.upiIdEncrypted),
      university: user.profile?.university
        ? {
            id: user.profile.university.id,
            name: user.profile.university.name,
            slug: user.profile.university.slug,
          }
        : null,
      gender: user.profile?.gender ?? null,
      state: user.profile?.state ?? null,
      city: user.profile?.city ?? null,
      qualification: user.profile?.qualification ?? null,
      specialization: user.profile?.specialization ?? null,
      stream: user.profile?.stream ?? null,
      yearOfStudy: user.profile?.yearOfStudy ?? null,
      graduationYear: user.profile?.graduationYear ?? null,
      yearInfoPrivate: user.profile?.yearInfoPrivate ?? false,
      goals: user.profile?.goals ?? [],
      dateOfBirth:
        user.profile?.dateOfBirth?.toISOString().slice(0, 10) ?? null,
      courseInterested: user.profile?.courseInterested ?? null,
      preferredLanguage: user.profile?.preferredLanguage ?? null,
      preferredMentorshipTiming:
        user.profile?.preferredMentorshipTiming ?? null,
    }),
  };
}
