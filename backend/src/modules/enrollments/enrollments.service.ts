import { createHash, randomUUID } from 'node:crypto';
import {
  BadRequestException,
  ConflictException,
  Inject,
  Injectable,
  Logger,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { Cron, CronExpression } from '@nestjs/schedule';
import {
  EnrollmentLeadRole,
  EnrollmentLeadStatus,
  NotificationType,
  Prisma,
  UserRole,
  VerificationStatus,
} from '@prisma/client';
import type { SupabaseClient } from '@supabase/supabase-js';
import { parsePhoneNumberFromString } from 'libphonenumber-js';
import { adminOrderBy } from '../../common/helpers/admin-sort.helper.js';
import { SlackNotifierService } from '../../common/slack/slack-notifier.service.js';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { CustomDegreesService } from '../profile-options/custom-degrees.service.js';
import {
  preferredSpelling,
  specializationKey,
} from '../profile-options/specialization-name.js';
import { SpecializationSuggestionsService } from '../profile-options/specialization-suggestions.service.js';
import { SUPABASE_BUCKETS, SUPABASE_CLIENT } from '../../supabase/index.js';
import { ReferralsService } from '../referrals/referrals.service.js';
import { UniversitiesService } from '../universities/universities.service.js';
import { UsersService } from '../users/users.service.js';
import {
  BaseLeadDto,
  CreateAspirantLeadDto,
  CreateMentorLeadDto,
} from './dto/create-lead.dto.js';
import { ListLeadsDto } from './dto/list-leads.dto.js';
import {
  AccountStepError,
  LEAD_ACCOUNT_FAILED,
  LEAD_WITHOUT_ACCOUNT,
  accountExportColumns,
  accountStepOf,
  describeAccountFailure,
  describeAccountStep,
  lastLine,
  type AccountStep,
} from './lead-account-failure.js';
import {
  customDegreeToQueue,
  specializationToQueue,
} from './lead-custom-options.js';
import { PHONE_TAKEN_MESSAGE } from './phone-signup-rule.js';
import { UpdateLeadDto } from './dto/update-lead.dto.js';
import {
  EnrollmentLeadAcknowledgement,
  EnrollmentLeadResponse,
  toEnrollmentLeadResponse,
} from './enrollment-lead-response.js';

const DEFAULT_LIMIT = 25;
const MAX_LIMIT = 100;

/** Uploaded college IDs live under their own prefix inside the existing
 * verification bucket, so a lead's document is never confused with a real
 * VerificationRequest's (which is keyed by `<userId>/`). */
const LEAD_DOCUMENT_PREFIX = 'enrollment-leads';

@Injectable()
export class EnrollmentsService {
  private readonly logger = new Logger(EnrollmentsService.name);

  constructor(
    private readonly prisma: PrismaService,
    @Inject(SUPABASE_CLIENT) private readonly supabase: SupabaseClient,
    private readonly slack: SlackNotifierService,
    private readonly usersService: UsersService,
    private readonly notifications: NotificationsService,
    private readonly universitiesService: UniversitiesService,
    private readonly customDegrees: CustomDegreesService,
    private readonly specializationSuggestions: SpecializationSuggestionsService,
    // UNI-43: applies the referral code typed on the website mentor form.
    // Last, and optional, so existing tests that build this service still work.
    @Optional() private readonly referrals?: ReferralsService,
  ) {}

  /** Same phoneHash derivation as AuthService.verifyOtp's production
   * (non-mock) path: sha256 of the whitespace-stripped phone string. Must
   * stay byte-for-byte identical to that method, or a website-provisioned
   * account will never be found by a later OTP login on the same number.
   * Safe here because `phone` is already this service's own E.164-
   * normalized value (see normalizePhone) — libphonenumber-js's E.164
   * output for a valid Indian number and the mobile client's own
   * `+91<digits>` string are the same shape, so the two sides hash
   * identically without needing to coordinate normalization logic. */
  private phoneHashFor(e164Phone: string): string {
    return createHash('sha256')
      .update(e164Phone.replace(/\s+/g, '').trim())
      .digest('hex');
  }

  /** E.164 so the (role, phone) uniqueness actually holds — otherwise the same
   * person typing "9876543210" and "+91 98765 43210" creates two leads. */
  private normalizePhone(raw: string): string {
    const parsed = parsePhoneNumberFromString(raw, 'IN');
    if (!parsed?.isValid()) {
      throw new BadRequestException('Enter a valid Indian mobile number');
    }
    return parsed.number;
  }

  private async uploadDocument(base64: string): Promise<string> {
    const buffer = Buffer.from(base64, 'base64');
    if (buffer.length === 0) {
      throw new BadRequestException(
        'documentBase64 did not decode to any bytes',
      );
    }

    const key = `${LEAD_DOCUMENT_PREFIX}/${randomUUID()}.jpg`;
    const { error } = await this.supabase.storage
      .from(SUPABASE_BUCKETS.VERIFICATION_DOCS)
      .upload(key, buffer, { contentType: 'image/jpeg', upsert: false });
    if (error) {
      throw new BadRequestException(
        `Failed to upload document: ${error.message}`,
      );
    }
    return key;
  }

  /**
   * Turns a lead submission into a real, immediately-usable account (per
   * explicit request): a website registration now provisions the actual
   * `User`/`UserProfile` row, pre-filled from what was submitted, so that
   * verifying OTP on the same phone in the app later logs straight into
   * this already-set-up account instead of a blank one that still needs
   * role selection or the onboarding wizard — findOrCreateByPhoneHash finds
   * it by the same phoneHash and returns isNewUser:false.
   *
   * Best-effort and non-fatal by design: this runs after the lead itself
   * is already safely upserted, wrapped in try/catch by both call sites,
   * so a bug or a transient DB/storage error here must never fail the
   * public form submission — worst case, the lead exists without a linked
   * account yet, exactly like before this feature existed.
   *
   * For a mentor with both a resolved universityId and an uploaded
   * document, also auto-submits their real VerificationRequest reusing the
   * already-uploaded file (same Supabase bucket, just a different key
   * prefix — see LEAD_DOCUMENT_PREFIX) rather than asking them to re-upload
   * inside the app, per explicit request. Skipped (left for the in-app
   * verification flow instead) when the college was only free-typed with
   * no matching University row, since VerificationRequest.universityId is
   * required.
   */
  private async provisionAccountFromLead(
    role: EnrollmentLeadRole,
    phone: string,
    dto: BaseLeadDto,
    profile: Prisma.UserProfileUncheckedCreateWithoutUserInput,
    mentorVerification?: {
      universityId: string | null;
      documentType?: Prisma.VerificationRequestUncheckedCreateInput['documentType'];
      documentKey: string | null;
    },
  ): Promise<string> {
    // Remember how far it got, so a failure says which step it stopped at.
    let step: AccountStep = 'account';
    try {
      return await this.provisionSteps(
        role,
        phone,
        dto,
        profile,
        mentorVerification,
        (reached) => {
          step = reached;
        },
      );
    } catch (err) {
      throw new AccountStepError(step, err);
    }
  }

  /** The work of `provisionAccountFromLead`, calling `reach` as it moves on to
   * the next step. */
  private async provisionSteps(
    role: EnrollmentLeadRole,
    phone: string,
    dto: BaseLeadDto,
    profile: Prisma.UserProfileUncheckedCreateWithoutUserInput,
    mentorVerification:
      | {
          universityId: string | null;
          documentType?: Prisma.VerificationRequestUncheckedCreateInput['documentType'];
          documentKey: string | null;
        }
      | undefined,
    reach: (step: AccountStep) => void,
  ): Promise<string> {
    const phoneHash = this.phoneHashFor(phone);

    const { user, isNewUser } =
      await this.usersService.provisionAccountFromLead({
        phoneHash,
        role:
          role === EnrollmentLeadRole.MENTOR
            ? UserRole.MENTOR
            : UserRole.ASPIRANT,
        displayName: dto.alias,
        realName: dto.fullName,
        profile,
      });

    // UNI-43: a referral code typed on the mentor sign-up form. Only for a
    // brand-new mentor account; a bad or unusable code never blocks sign-up.
    const referralCode = (dto as { referralCode?: string }).referralCode;
    if (
      isNewUser &&
      user.role === UserRole.MENTOR &&
      referralCode &&
      this.referrals
    ) {
      await this.referrals
        .applyForNewAccount(user.id, referralCode)
        .catch((err) =>
          this.logger.warn(
            `Referral code from the website form was not applied for ${user.id}: ${err}`,
          ),
        );
    }

    // The alias they typed was already used, so they got the next free one
    // ("John" -> "John1"). Tell them, so a changed name is never a surprise.
    const requestedAlias = dto.alias?.trim();
    if (
      isNewUser &&
      requestedAlias &&
      user.displayName.toLowerCase() !== requestedAlias.toLowerCase()
    ) {
      await this.notifications
        .send({
          userId: user.id,
          type: NotificationType.SYSTEM,
          title: 'Your alias was changed',
          body: `"${requestedAlias}" was already taken, so your alias is "${user.displayName}". You can change it any time in your profile.`,
        })
        .catch((err) =>
          this.logger.warn(
            `Alias-changed notification failed for ${user.id}: ${err}`,
          ),
        );
    }

    // Turn a web-form doc + resolved college into a real VerificationRequest
    // so it lands in the admin queue — instead of silently dropping it. This
    // fires for a brand-new mentor account AND for an EXISTING mentor account
    // (same phone) that still isn't verified and has nothing pending: before,
    // a re-submission on an existing number threw the doc/college away
    // entirely. Skipped when the college was only free-typed (no University
    // row — VerificationRequest.universityId is required) or no doc was
    // attached.
    const verifDoc =
      user.role === UserRole.MENTOR &&
      mentorVerification?.universityId &&
      mentorVerification.documentType &&
      mentorVerification.documentKey
        ? {
            universityId: mentorVerification.universityId,
            documentType: mentorVerification.documentType,
            documentKey: mentorVerification.documentKey,
          }
        : null;

    if (verifDoc) {
      reach('document');
      // For an existing account: only (re)submit from a state that can be —
      // not already VERIFIED/SUSPENDED, and not with a request already in
      // the review queue (SUBMITTED/UNDER_REVIEW).
      const pendingCount = isNewUser
        ? 0
        : await this.prisma.verificationRequest.count({
            where: {
              userId: user.id,
              status: {
                in: [
                  VerificationStatus.SUBMITTED,
                  VerificationStatus.UNDER_REVIEW,
                ],
              },
            },
          });
      const canSubmit =
        isNewUser ||
        (pendingCount === 0 &&
          user.verificationStatus !== VerificationStatus.VERIFIED &&
          user.verificationStatus !== VerificationStatus.SUSPENDED);

      if (canSubmit) {
        await this.prisma.$transaction([
          this.prisma.verificationRequest.create({
            data: {
              userId: user.id,
              universityId: verifDoc.universityId,
              documentType: verifDoc.documentType,
              documentKey: verifDoc.documentKey,
              status: VerificationStatus.SUBMITTED,
              submittedAt: new Date(),
            },
          }),
          this.prisma.user.update({
            where: { id: user.id },
            data: { verificationStatus: VerificationStatus.SUBMITTED },
          }),
        ]);

        await this.notifications
          .send({
            userId: user.id,
            type: NotificationType.VERIFICATION,
            title: 'Verification received',
            body: "We've got your documents from your web registration — you'll be notified once an admin reviews them.",
          })
          .catch((err) =>
            this.logger.warn(
              `Web verification notification failed for ${user.id}: ${err}`,
            ),
          );
      }
    }

    reach('link');
    await this.prisma.enrollmentLead.update({
      where: { role_phone: { role, phone } },
      data: {
        convertedUserId: user.id,
        status: EnrollmentLeadStatus.CONVERTED,
        // The account exists now, so any earlier failure no longer applies.
        accountFailureReason: null,
        accountFailedAt: null,
        accountFailureStep: null,
      },
    });
    return user.id;
  }

  /**
   * The website form submits a course or specialization someone typed in the
   * same field as a picked one, and — unlike the mobile app — has no logged-in
   * user to call the approval endpoints with. So the backend queues them here,
   * for the account the lead just became, exactly as the app does:
   *  - a typed course that isn't a built-in or approved one → the admin
   *    "Degrees" queue;
   *  - a typed specialization missing from the mentor's college list → the
   *    admin "Specializations" queue (`degreeKey` is the curated program the
   *    college's list is kept under; null when this degree has none).
   * Best-effort and silent: this is a side effect of sign-up, never a reason
   * to fail it, and every failure (not a mentor yet, queue full, odd text) just
   * leaves the typed text on the lead exactly as before.
   */
  private async queueTypedChoices(
    userId: string,
    choices: {
      stream?: string;
      degree?: string;
      universityId?: string | null;
      degreeKey?: string | null;
      specialization?: string;
    },
  ): Promise<void> {
    const degree = customDegreeToQueue(choices.stream, choices.degree);
    if (degree) {
      await this.customDegrees
        .submit(userId, degree)
        .catch((err) =>
          this.logger.warn(`Custom degree not queued for ${userId}: ${err}`),
        );
    }

    const specialization = specializationToQueue(choices.specialization);
    if (specialization && choices.universityId && choices.degreeKey) {
      await this.specializationSuggestions
        .submit(userId, {
          universityId: choices.universityId,
          degree: choices.degreeKey,
          name: specialization,
        })
        .catch((err) =>
          this.logger.warn(`Specialization not queued for ${userId}: ${err}`),
        );
    }
  }

  /** The curated Program name a mentor's degree is stored under for the
   * specialization queue — null for degrees with no per-college list (and for
   * Medical Doctorate/Others, whose list is not the college's own; the app
   * skips those too). */
  private curatedDegreeKey(stream?: string, degree?: string): string | null {
    if (!stream || !degree) return null;
    if (
      stream === 'Medical' &&
      (degree === 'Doctorate' || degree === 'Others')
    ) {
      return null;
    }
    if (!EnrollmentsService.SPECIALIZATION_SUGGESTION_STREAMS.has(stream)) {
      return null;
    }
    const name =
      EnrollmentsService.CURATED_PROGRAM_NAME_BY_STREAM_DEGREE[stream]?.[
        degree
      ];
    return name ? name.toUpperCase() : null;
  }

  /**
   * Shared write path for both public forms.
   *
   * Upserts on (role, phone) rather than erroring on a duplicate: someone who
   * fills the form twice — a common thing on marketing pages, e.g. after a
   * network blip — should end up with one corrected lead, not a hard failure
   * or a second row for sales to call twice. The CRM columns (status,
   * adminNote, convertedUserId) are deliberately excluded from the update, so
   * a resubmission can never reset a lead that has already been contacted or
   * converted back to NEW.
   */
  private async upsertLead(
    role: EnrollmentLeadRole,
    dto: BaseLeadDto,
    // Exactly the columns that are NOT shared or server-owned — so a field
    // handled by `shared` below can't be quietly passed in here twice, and a
    // caller can't reach the CRM columns through this path at all.
    roleSpecific: Partial<
      Omit<
        Prisma.EnrollmentLeadUncheckedCreateInput,
        | 'id'
        | 'role'
        | 'phone'
        | 'status'
        | 'convertedUserId'
        | 'adminNote'
        | 'createdAt'
        | 'updatedAt'
        | 'fullName'
        | 'email'
        | 'dateOfBirth'
        | 'gender'
        | 'state'
        | 'city'
        | 'stream'
      >
    >,
  ): Promise<EnrollmentLeadAcknowledgement> {
    const phone = this.normalizePhone(dto.phone);

    // Absent answers stay `undefined` rather than becoming `null`, which is
    // what makes the upsert below safe: Prisma reads undefined as "use the
    // column default" on create (null, or [] for the arrays) and as "leave
    // this column alone" on update. So someone who re-submits a shorter form
    // — a half-filled retry after a dropped connection, say — corrects what
    // they did fill in without erasing what they'd told us the first time.
    const shared = {
      fullName: dto.fullName.trim(),
      email: dto.email?.trim(),
      dateOfBirth: dto.dateOfBirth ? new Date(dto.dateOfBirth) : undefined,
      gender: dto.gender,
      state: dto.state,
      city: dto.city,
      stream: dto.stream,
      ...roleSpecific,
    };

    // Checked ahead of the upsert (rather than inferred from the result)
    // because upsert's return value doesn't say which branch it took, and
    // the alert below should only fire for a genuinely new lead, not every
    // resubmission-as-correction this upsert also handles.
    const existed = await this.prisma.enrollmentLead.findUnique({
      where: { role_phone: { role, phone } },
      select: { id: true },
    });

    const lead = await this.prisma.enrollmentLead.upsert({
      where: { role_phone: { role, phone } },
      create: { role, phone, ...shared },
      update: shared,
    });

    if (!existed) {
      await this.slack.send(
        `:wave: New ${role.toLowerCase()} lead — ${shared.fullName} (${phone})`,
      );
    }

    return { id: lead.id, role: lead.role, status: lead.status };
  }

  /** Whether nobody has this display name yet (letter case ignored, like the
   * database's unique rule). Public, so it returns only the yes/no. */
  async isAliasAvailable(alias: string): Promise<{ available: boolean }> {
    const taken = await this.prisma.user.findFirst({
      where: { displayName: { equals: alias.trim(), mode: 'insensitive' } },
      select: { id: true },
    });
    return { available: taken === null };
  }

  /** Whether this number is free to sign up with: a number can only ever be
   * used for one account, so it is taken the moment any account has it — for
   * either role, with no exceptions. Public, so it answers only yes/no. */
  async isPhoneAvailable(rawPhone: string): Promise<{ available: boolean }> {
    const phone = this.normalizePhone(rawPhone);
    const existing = await this.prisma.user.findUnique({
      where: { phoneHash: this.phoneHashFor(phone) },
      select: { id: true },
    });
    return { available: existing === null };
  }

  /** The server-side authority for the same rule, so a form that skipped the
   * check (or an old cached page) still can't make a second account. Runs
   * before anything is uploaded or saved. */
  private async assertPhoneAvailable(rawPhone: string): Promise<void> {
    const { available } = await this.isPhoneAvailable(rawPhone);
    if (!available) throw new ConflictException(PHONE_TAKEN_MESSAGE);
  }

  /** Only accepts a universityId that actually resolves — a bad id from a
   * stale cached page would otherwise fail the FK and 500 the whole form.
   * The typed college name always survives regardless. */
  private async resolveUniversityId(
    universityId: string | undefined,
  ): Promise<string | null> {
    if (!universityId) return null;
    const university = await this.prisma.university.findUnique({
      where: { id: universityId },
      select: { id: true },
    });
    return university?.id ?? null;
  }

  /**
   * Remembers on the lead why its account could not be created, and when, so
   * the admin "Account creation" page can list it. Creating the account is a
   * best-effort step after the lead is saved, so without this a failure only
   * reached the server log and nobody noticed for days. It runs inside the
   * catch that keeps the public form working, so it must never throw.
   */
  private async recordAccountFailure(
    leadId: string,
    err: unknown,
  ): Promise<void> {
    try {
      await this.prisma.enrollmentLead.update({
        where: { id: leadId },
        data: {
          accountFailureReason: describeAccountFailure(err),
          accountFailedAt: new Date(),
          accountFailureStep: accountStepOf(err),
        },
      });
    } catch (recordErr) {
      this.logger.warn(
        `Could not record the account failure on lead ${leadId}: ${recordErr}`,
      );
    }
  }

  /**
   * Tells the team in Slack that a website sign-up did not finish becoming an
   * account, with where it stopped and why. Slack otherwise only says that a new
   * lead arrived, which is true whether or not the account was created, so
   * without this a failure is visible only on the admin Account creation page.
   * It runs inside the catch that keeps the public form working, so it must
   * never throw, and it is not sent for an admin's retry (the admin is already
   * looking).
   */
  private async alertAccountNotCreated(
    role: 'aspirant' | 'mentor',
    dto: BaseLeadDto,
    err: unknown,
  ): Promise<void> {
    try {
      let phone = dto.phone;
      try {
        phone = this.normalizePhone(dto.phone);
      } catch {
        // Shown as typed: the number itself may be why the account failed.
      }
      const step = describeAccountStep(accountStepOf(err));
      await this.slack.send(
        `:warning: A website sign-up did not finish becoming an account: ${role} ${dto.fullName.trim()} (${phone}).${step ? ` Stopped at: ${step}.` : ''} ${describeAccountFailure(err)} Details are under Account creation in the admin panel.`,
      );
    } catch (alertErr) {
      this.logger.warn(`Slack alert for a failed account failed: ${alertErr}`);
    }
  }

  async createAspirantLead(
    dto: CreateAspirantLeadDto,
  ): Promise<EnrollmentLeadAcknowledgement> {
    await this.assertPhoneAvailable(dto.phone);
    const universityId = await this.resolveUniversityId(dto.universityId);

    const ack = await this.upsertLead(EnrollmentLeadRole.ASPIRANT, dto, {
      alias: dto.alias,
      qualification: dto.qualification,
      universityId: universityId ?? undefined,
      collegeName: dto.collegeName,
      specialization: dto.specialization,
      courseInterested: dto.courseInterested,
      preferredLanguage: dto.preferredLanguage,
      preferredMentorshipTiming: dto.preferredMentorshipTiming,
    });

    let accountCreated = false;
    try {
      const userId = await this.provisionAccountFromLead(
        EnrollmentLeadRole.ASPIRANT,
        this.normalizePhone(dto.phone),
        dto,
        {
          gender: dto.gender,
          state: dto.state,
          city: dto.city,
          stream: dto.stream,
          dateOfBirth: dto.dateOfBirth ? new Date(dto.dateOfBirth) : undefined,
          qualification: dto.qualification,
          specialization: dto.specialization,
          courseInterested: dto.courseInterested,
          preferredLanguage: dto.preferredLanguage,
          preferredMentorshipTiming: dto.preferredMentorshipTiming,
          universityId: universityId ?? undefined,
        },
      );
      accountCreated = true;
      // Only the typed course: an aspirant's specialization is an interest,
      // not a program their college offers, so there is no college list to grow.
      await this.queueTypedChoices(userId, {
        stream: dto.stream,
        degree: dto.qualification,
      });
    } catch (err) {
      // Never let account provisioning fail the public form submission --
      // the lead above is already safely saved either way.
      this.logger.error(
        `Failed to provision account for aspirant lead ${ack.id}`,
        err instanceof Error ? err.stack : String(err),
      );
      if (!accountCreated) {
        await this.recordAccountFailure(ack.id, err);
        await this.alertAccountNotCreated('aspirant', dto, err);
      }
    }

    return ack;
  }

  /**
   * Mirrors CURATED_DEGREE_MAP_BY_STREAM in web/components/MentorForm.tsx
   * -- the form's raw degree label (what dto.degree actually carries,
   * e.g. "PG", "B.Tech/B.E", "UG") is NOT the same string as the
   * Program.name that degree's curated dataset was seeded under (e.g.
   * "MD/MS", "B.Tech", "Law-UG") -- only a few of the ten curated degrees
   * happen to coincide (DNB, Medical's "Diploma", MDS, DM/MCh). Needed
   * here so mapSpecializationToCollege looks up the *actual* Program row
   * instead of silently finding nothing for most streams. There is
   * nothing that enforces these two maps stay identical -- if
   * MentorForm.tsx's map changes, this one needs the same edit by hand.
   */
  /**
   * Mirrors SPECIALIZATION_SUGGESTION_STREAMS in
   * web/components/MentorForm.tsx -- must be kept in sync by hand, same
   * caveat as CURATED_PROGRAM_NAME_BY_STREAM_DEGREE below. Started
   * Medical-only (verified live end to end, including that Dental/
   * Engineering/Law stayed on the old "college's own list only"
   * behavior while this was Medical-scoped); now extended to every
   * stream with a curated per-college specialization dataset (see
   * scripts/data/README.md), per explicit request.
   */
  private static readonly SPECIALIZATION_SUGGESTION_STREAMS = new Set([
    'Medical',
    'Dental',
    'Engineering',
    'Law',
  ]);

  private static readonly CURATED_PROGRAM_NAME_BY_STREAM_DEGREE: Record<
    string,
    Record<string, string>
  > = {
    Medical: {
      DNB: 'DNB',
      PG: 'MD/MS',
      'MD/MS': 'MD/MS',
      Doctorate: 'MD/MS',
      Others: 'MD/MS',
      'DM/MCh': 'DM/MCh',
      Diploma: 'Diploma',
    },
    Dental: { MDS: 'MDS' },
    Engineering: {
      'B.Tech/B.E': 'B.Tech',
      'M.Tech/M.E': 'M.Tech',
      Diploma: 'Diploma-Engg',
    },
    Law: { UG: 'Law-UG', PG: 'Law-PG' },
  };

  /**
   * "Learn as you go" for the curated per-college specialization datasets
   * (see scripts/data/README.md) — they're necessarily incomplete, so a
   * mentor whose real specialization isn't yet mapped to their specific
   * college has to type it. If what they typed exactly matches (case-
   * insensitive) a specialization already known *somewhere* in this
   * stream+degree's overall dataset — a real, recognized value, not a
   * typo or something we've never seen — and the picked college's own
   * Program doesn't have it yet, add it there too (in its existing
   * canonical casing), so the next mentor who picks this same college
   * sees it directly instead of having to search the full list. An
   * unrecognized value is never added — it stays exactly what it was, a
   * plain string on this lead, with zero effect on the curated dataset.
   * Best-effort and silent: this is a side-effect of lead submission, not
   * the point of it, so any failure here must never fail the submission
   * itself. A no-op for any stream not in SPECIALIZATION_SUGGESTION_STREAMS
   * (Medical only, for now -- see that constant), and for any stream or
   * degree with no curated per-college dataset at all -- there's simply
   * nothing to map onto.
   */
  private async mapSpecializationToCollege(
    universityId: string,
    degree: string,
    stream: string,
    specialization: string,
  ): Promise<void> {
    if (!EnrollmentsService.SPECIALIZATION_SUGGESTION_STREAMS.has(stream))
      return;
    try {
      const curatedName =
        EnrollmentsService.CURATED_PROGRAM_NAME_BY_STREAM_DEGREE[stream]?.[
          degree
        ] ?? degree;
      const programName = curatedName.toUpperCase();
      const program = await this.prisma.program.findUnique({
        where: { universityId_name: { universityId, name: programName } },
      });
      if (!program) return;

      const typedKey = specializationKey(specialization);
      const alreadyMapped = program.specializations.some(
        (s) => specializationKey(s) === typedKey,
      );
      if (alreadyMapped) return;

      const siblingPrograms = await this.prisma.program.findMany({
        where: { name: programName, university: { stream } },
        select: { specializations: true },
      });
      const spellings = new Map<string, number>();
      for (const s of siblingPrograms.flatMap((p) => p.specializations)) {
        if (specializationKey(s) === typedKey) {
          spellings.set(s, (spellings.get(s) ?? 0) + 1);
        }
      }
      if (spellings.size === 0) return; // not a recognized value -- leave the curated dataset alone
      const canonical = preferredSpelling(spellings);

      await this.prisma.program.update({
        where: { id: program.id },
        data: { specializations: { push: canonical } },
      });
    } catch {
      // Best-effort only -- never let this break lead submission.
    }
  }

  async createMentorLead(
    dto: CreateMentorLeadDto,
  ): Promise<EnrollmentLeadAcknowledgement> {
    await this.assertPhoneAvailable(dto.phone);
    let universityId = await this.resolveUniversityId(dto.universityId);

    // The web form lets a mentor type a college that isn't in the dropdown.
    // Without an id, `provisionAccountFromLead` can't create a
    // VerificationRequest (its `universityId` is required) — so the college
    // ID they just uploaded ends up stranded on the lead, never reaching
    // the admin queue. Resolve the typed name to a real University row
    // (created `isActive: false`, same as the in-app find-or-create path)
    // whenever there's a document to attach, so verification always lands.
    if (
      !universityId &&
      dto.documentBase64 &&
      dto.collegeName?.trim() &&
      dto.state?.trim()
    ) {
      const resolved = await this.universitiesService.findOrCreateByName({
        name: dto.collegeName.trim(),
        state: dto.state.trim(),
        city: dto.city?.trim() || dto.state.trim(),
        stream: dto.stream,
      });
      universityId = resolved.id;
    }

    if (
      universityId &&
      dto.degree &&
      dto.stream &&
      dto.specialization?.trim()
    ) {
      await this.mapSpecializationToCollege(
        universityId,
        dto.degree,
        dto.stream,
        dto.specialization.trim(),
      );
    }

    const documentKey = dto.documentBase64
      ? await this.uploadDocument(dto.documentBase64)
      : null;

    const ack = await this.upsertLead(EnrollmentLeadRole.MENTOR, dto, {
      alias: dto.alias,
      universityId: universityId ?? undefined,
      collegeName: dto.collegeName,
      degree: dto.degree,
      specialization: dto.specialization,
      currentStatus: dto.currentStatus,
      yearOfStudy: dto.yearOfStudy,
      graduationYear: dto.graduationYear,
      yearInfoPrivate: dto.yearInfoPrivate,
      languages: dto.languages,
      availableDays: dto.availableDays,
      documentType: dto.documentType,
      // Undefined (not null) when no new file came in, so re-filling the form
      // without re-attaching keeps the document already on file.
      documentKey: documentKey ?? undefined,
    });

    let accountCreated = false;
    try {
      const userId = await this.provisionAccountFromLead(
        EnrollmentLeadRole.MENTOR,
        this.normalizePhone(dto.phone),
        dto,
        {
          gender: dto.gender,
          state: dto.state,
          city: dto.city,
          stream: dto.stream,
          dateOfBirth: dto.dateOfBirth ? new Date(dto.dateOfBirth) : undefined,
          // Mentor's "degree" answer is the same UserProfile.qualification
          // column an aspirant's answer lands in (dual-purpose, mirroring
          // the mobile onboarding wizard's own mapping -- see
          // mentor_onboarding_screen.dart's `qualification: _degree`).
          qualification: dto.degree,
          specialization: dto.specialization,
          yearOfStudy: dto.yearOfStudy,
          graduationYear: dto.graduationYear,
          yearInfoPrivate: dto.yearInfoPrivate ?? false,
          languages: dto.languages ?? [],
          availableDays: dto.availableDays ?? [],
          universityId: universityId ?? undefined,
        },
        { universityId, documentType: dto.documentType, documentKey },
      );
      accountCreated = true;
      await this.queueTypedChoices(userId, {
        stream: dto.stream,
        degree: dto.degree,
        universityId,
        degreeKey: this.curatedDegreeKey(dto.stream, dto.degree),
        specialization: dto.specialization,
      });
    } catch (err) {
      this.logger.error(
        `Failed to provision account for mentor lead ${ack.id}`,
        err instanceof Error ? err.stack : String(err),
      );
      if (!accountCreated) {
        await this.recordAccountFailure(ack.id, err);
        await this.alertAccountNotCreated('mentor', dto, err);
      }
    }

    return ack;
  }

  /** ADMIN — cursor-paginated, newest first. */
  async findAll(
    query: ListLeadsDto,
  ): Promise<{ data: EnrollmentLeadResponse[]; nextCursor: string | null }> {
    const take = Math.min(query.limit ?? DEFAULT_LIMIT, MAX_LIMIT);

    const where: Prisma.EnrollmentLeadWhereInput = {
      ...(query.role && { role: query.role }),
      // Before the status filter, so a status picked on purpose wins over the
      // "not rejected" default of these.
      ...(query.account === 'failed' && LEAD_ACCOUNT_FAILED),
      ...(query.account === 'missing' && LEAD_WITHOUT_ACCOUNT),
      ...(query.status && { status: query.status }),
      ...(query.search && {
        OR: [
          { fullName: { contains: query.search, mode: 'insensitive' } },
          { phone: { contains: query.search } },
          { email: { contains: query.search, mode: 'insensitive' } },
          { collegeName: { contains: query.search, mode: 'insensitive' } },
        ],
      }),
    };

    const rows = await this.prisma.enrollmentLead.findMany({
      where,
      include: { university: { select: { name: true } } },
      orderBy: adminOrderBy(query.sortBy, query.sortDir, {
        created: 'createdAt',
        name: 'fullName',
        status: 'status',
        role: 'role',
      }),
      take: take + 1,
      ...(query.cursor && { cursor: { id: query.cursor }, skip: 1 }),
    });

    const hasMore = rows.length > take;
    const page = hasMore ? rows.slice(0, take) : rows;

    return {
      data: page.map(toEnrollmentLeadResponse),
      nextCursor: hasMore ? page[page.length - 1].id : null,
    };
  }

  /** ADMIN — counts for the dashboard cards, one grouped query. */
  async stats(): Promise<{
    total: number;
    byStatus: Record<string, number>;
    byRole: Record<string, number>;
    /** Leads with no account where the server recorded why it failed. */
    accountFailed: number;
    /** Every lead with no account that was not rejected, including older ones
     * from before the website made accounts, which have no recorded reason. */
    withoutAccount: number;
  }> {
    const [byStatus, byRole, total, accountFailed, withoutAccount] =
      await Promise.all([
        this.prisma.enrollmentLead.groupBy({ by: ['status'], _count: true }),
        this.prisma.enrollmentLead.groupBy({ by: ['role'], _count: true }),
        this.prisma.enrollmentLead.count(),
        this.prisma.enrollmentLead.count({ where: LEAD_ACCOUNT_FAILED }),
        this.prisma.enrollmentLead.count({ where: LEAD_WITHOUT_ACCOUNT }),
      ]);

    return {
      total,
      byStatus: Object.fromEntries(byStatus.map((r) => [r.status, r._count])),
      byRole: Object.fromEntries(byRole.map((r) => [r.role, r._count])),
      accountFailed,
      withoutAccount,
    };
  }

  /**
   * A same summary every morning instead of someone having to open the
   * admin panel to notice new signups. Scoped to enrollment leads only for
   * now — pending verifications and open reports live in other modules and
   * are a natural next addition, not pulled in here yet to keep this
   * change self-contained to the enrollments domain.
   */
  @Cron(CronExpression.EVERY_DAY_AT_8AM)
  async sendDailyDigest(): Promise<void> {
    const since = new Date(Date.now() - 24 * 60 * 60 * 1000);
    const [newLeads, newByRole] = await Promise.all([
      this.prisma.enrollmentLead.count({ where: { createdAt: { gt: since } } }),
      this.prisma.enrollmentLead.groupBy({
        by: ['role'],
        where: { createdAt: { gt: since } },
        _count: true,
      }),
    ]);

    if (newLeads === 0) return;

    const byRoleLine = newByRole
      .map((r) => `${r._count} ${r.role.toLowerCase()}`)
      .join(', ');
    await this.slack.send(
      `:sunrise: ${newLeads} new enrollment lead(s) in the last 24h (${byRoleLine})`,
    );
  }

  async findById(id: string): Promise<EnrollmentLeadResponse> {
    const lead = await this.prisma.enrollmentLead.findUnique({
      where: { id },
      include: { university: { select: { name: true } } },
    });
    if (!lead) {
      throw new NotFoundException(`Enrollment lead '${id}' not found`);
    }
    return toEnrollmentLeadResponse(lead);
  }

  /** Short-lived signed URL for the uploaded college ID — the raw storage key
   * never leaves the server, same contract as VerificationService. */
  async getDocumentUrl(id: string): Promise<string> {
    const lead = await this.prisma.enrollmentLead.findUnique({ where: { id } });
    if (!lead) {
      throw new NotFoundException(`Enrollment lead '${id}' not found`);
    }
    if (!lead.documentKey) {
      throw new NotFoundException(
        `Enrollment lead '${id}' has no uploaded document`,
      );
    }

    const { data, error } = await this.supabase.storage
      .from(SUPABASE_BUCKETS.VERIFICATION_DOCS)
      .createSignedUrl(lead.documentKey, 300);
    if (error || !data) {
      throw new BadRequestException(
        `Failed to sign document URL: ${error?.message}`,
      );
    }
    return data.signedUrl;
  }

  async update(
    id: string,
    dto: UpdateLeadDto,
  ): Promise<EnrollmentLeadResponse> {
    const lead = await this.prisma.enrollmentLead.findUnique({ where: { id } });
    if (!lead) {
      throw new NotFoundException(`Enrollment lead '${id}' not found`);
    }

    if (dto.convertedUserId) {
      const user = await this.prisma.user.findUnique({
        where: { id: dto.convertedUserId },
        select: { id: true },
      });
      if (!user) {
        throw new BadRequestException(
          `User '${dto.convertedUserId}' not found`,
        );
      }
    }

    const updated = await this.prisma.enrollmentLead.update({
      where: { id },
      data: {
        ...(dto.status && { status: dto.status }),
        ...(dto.adminNote !== undefined && { adminNote: dto.adminNote }),
        ...(dto.convertedUserId !== undefined && {
          convertedUserId: dto.convertedUserId,
          // Recording the linked account IS the conversion — keeping the two
          // in sync here means an admin can't leave a lead marked NEW while
          // its account already exists.
          status: EnrollmentLeadStatus.CONVERTED,
          // ...and an account that exists means there is nothing left to retry.
          accountFailureReason: null,
          accountFailedAt: null,
          accountFailureStep: null,
        }),
      },
      include: { university: { select: { name: true } } },
    });

    return toEnrollmentLeadResponse(updated);
  }

  /**
   * ADMIN: re-run account creation for a lead that never became an account
   * (it failed when the person submitted the website form). Uses the details
   * and college-ID document already saved on the lead -- nothing is uploaded
   * again -- and goes through the same path as the form, so the account, the
   * mentor's verification request and the notifications are created exactly
   * as they would have been.
   *
   * `alias` is optional: leave it out to use what the person typed; if the
   * name is taken the next free one is used ("John" -> "John1").
   */
  async retryAccount(
    id: string,
    alias?: string,
  ): Promise<EnrollmentLeadResponse> {
    const lead = await this.prisma.enrollmentLead.findUnique({ where: { id } });
    if (!lead) {
      throw new NotFoundException(`Enrollment lead '${id}' not found`);
    }
    if (lead.convertedUserId) {
      throw new ConflictException('This lead already has an account.');
    }

    const dto = {
      fullName: lead.fullName,
      alias: alias?.trim() || lead.alias?.trim() || undefined,
    } as BaseLeadDto;
    const common = {
      gender: lead.gender ?? undefined,
      state: lead.state ?? undefined,
      city: lead.city ?? undefined,
      stream: lead.stream ?? undefined,
      dateOfBirth: lead.dateOfBirth ?? undefined,
      universityId: lead.universityId ?? undefined,
    };

    try {
      if (lead.role === EnrollmentLeadRole.MENTOR) {
        await this.provisionAccountFromLead(
          EnrollmentLeadRole.MENTOR,
          lead.phone,
          dto,
          {
            ...common,
            qualification: lead.degree ?? undefined,
            specialization: lead.specialization ?? undefined,
            yearOfStudy: lead.yearOfStudy ?? undefined,
            graduationYear: lead.graduationYear ?? undefined,
            yearInfoPrivate: lead.yearInfoPrivate,
            languages: lead.languages,
            availableDays: lead.availableDays,
          },
          {
            universityId: lead.universityId,
            documentType: lead.documentType ?? undefined,
            documentKey: lead.documentKey,
          },
        );
      } else {
        await this.provisionAccountFromLead(
          EnrollmentLeadRole.ASPIRANT,
          lead.phone,
          dto,
          {
            ...common,
            qualification: lead.qualification ?? undefined,
            specialization: lead.specialization ?? undefined,
            courseInterested: lead.courseInterested ?? undefined,
            preferredLanguage: lead.preferredLanguage ?? undefined,
            preferredMentorshipTiming:
              lead.preferredMentorshipTiming ?? undefined,
          },
        );
      }
    } catch (err) {
      this.logger.error(
        `Retry of account creation failed for lead ${id}`,
        err instanceof Error ? err.stack : String(err),
      );
      // Keep the lead's reason current: the latest attempt is what an admin
      // needs to see, not the one from the original sign-up.
      await this.recordAccountFailure(id, err);
      const text = err instanceof Error ? err.message : String(err);
      if (/converted_user_id/i.test(text)) {
        throw new ConflictException(
          'This phone number already has an account that is linked to another lead, so this lead cannot be linked to it.',
        );
      }
      throw new BadRequestException(
        `Could not create the account: ${lastLine(text)}`,
      );
    }

    return this.findById(id);
  }

  /** ADMIN bulk status change — e.g. mark a batch "Contacted" after a call
   * session. `updateMany` silently no-ops on ids that don't exist rather
   * than throwing, same as every other bulk-by-id-list operation in the
   * app; `updated` in the response is however many rows actually matched,
   * so a stale/typo'd id in the batch is visible without failing the rest. */
  async bulkUpdateStatus(
    ids: string[],
    status: EnrollmentLeadStatus,
  ): Promise<{ updated: number }> {
    const result = await this.prisma.enrollmentLead.updateMany({
      where: { id: { in: ids } },
      data: { status },
    });
    return { updated: result.count };
  }

  /** ADMIN — CSV of every lead matching the filters, for offline follow-up.
   * Unpaginated by design: the point is to hand sales the whole list. */
  async exportCsv(query: ListLeadsDto): Promise<string> {
    const where: Prisma.EnrollmentLeadWhereInput = {
      ...(query.role && { role: query.role }),
      ...(query.account === 'failed' && LEAD_ACCOUNT_FAILED),
      ...(query.account === 'missing' && LEAD_WITHOUT_ACCOUNT),
      ...(query.status && { status: query.status }),
    };

    const rows = await this.prisma.enrollmentLead.findMany({
      where,
      include: { university: { select: { name: true } } },
      orderBy: { createdAt: 'desc' },
    });

    const columns: [
      string,
      (l: EnrollmentLeadResponse) => string | number | null | undefined,
    ][] = [
      ['Submitted', (l) => l.createdAt.toISOString()],
      ['Role', (l) => l.role],
      ['Status', (l) => l.status],
      ['Name', (l) => l.fullName],
      ['Phone', (l) => l.phone],
      ['Email', (l) => l.email],
      ['Date of birth', (l) => l.dateOfBirth?.toISOString().slice(0, 10)],
      ['Gender', (l) => l.gender],
      ['State', (l) => l.state],
      ['City', (l) => l.city],
      ['Stream', (l) => l.stream],
      ['Qualification', (l) => l.qualification],
      ['Course interested', (l) => l.courseInterested],
      ['Preferred language', (l) => l.preferredLanguage],
      ['Preferred timing', (l) => l.preferredMentorshipTiming],
      ['Alias', (l) => l.alias],
      ['College', (l) => l.universityName ?? l.collegeName],
      ['Degree', (l) => l.degree],
      ['Specialization', (l) => l.specialization],
      ['Current status', (l) => l.currentStatus],
      ['Year of study', (l) => l.yearOfStudy],
      ['Graduation year', (l) => l.graduationYear],
      ['Year info private', (l) => (l.yearInfoPrivate ? 'Yes' : 'No')],
      ['Languages', (l) => l.languages.join('; ')],
      ['Available days', (l) => l.availableDays.join('; ')],
      ['ID uploaded', (l) => (l.hasDocument ? 'Yes' : 'No')],
      ['Admin note', (l) => l.adminNote],
      // Added last, so a spreadsheet that already reads the columns above still
      // lines up. The Account creation page exports through here.
      ['Has account', (l) => accountExportColumns(l).hasAccount],
      ['Account stopped at', (l) => accountExportColumns(l).step],
      ['Account problem', (l) => accountExportColumns(l).reason],
      ['Account problem time', (l) => accountExportColumns(l).failedAt],
    ];

    // Excel reads a leading "=", "+", "-" or "@" as a formula, so a crafted
    // free-text answer could execute on whoever opens the export. Prefixing a
    // quote neutralises it while still displaying the original text.
    //
    // E.164 phone numbers are exempt: they also start with "+", they are the
    // column whoever opens this file actually needs to copy and dial, and they
    // cannot be hostile — the value is not user text but the output of
    // libphonenumber's normalisation (see normalizePhone), so it is always
    // "+" followed by digits and nothing else.
    const isNormalizedPhone = (str: string): boolean =>
      /^\+\d{6,15}$/.test(str);

    const escape = (value: string | number | null | undefined): string => {
      if (value === null || value === undefined) return '';
      const str = String(value);
      const safe =
        /^[=+\-@]/.test(str) && !isNormalizedPhone(str) ? `'${str}` : str;
      return `"${safe.replace(/"/g, '""')}"`;
    };

    const header = columns.map(([name]) => escape(name)).join(',');
    const body = rows
      .map(toEnrollmentLeadResponse)
      .map((lead) => columns.map(([, get]) => escape(get(lead))).join(','))
      .join('\n');

    return `${header}\n${body}`;
  }
}
