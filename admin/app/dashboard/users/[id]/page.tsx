import Link from 'next/link';
import { notFound } from 'next/navigation';
import { backendFetch, BackendApiError } from '../../../../lib/backend';
import { getAdminEmail } from '../../../../lib/adminAuth';
import { DashboardShell } from '../../DashboardShell';
import { BanToggle, OfficialToggle, VerificationDocButton } from './interactive';
import { DangerZone } from './DangerZone';
import { EditUserPanel } from './EditUserPanel';
import { WalletPanel } from './WalletPanel';
import type { LedgerPage } from './actions';
import { accountStatus } from '../../../../lib/account-status';

interface AdminUserDetail {
  id: string;
  displayName: string;
  realName: string | null;
  /** Mobile number, decrypted by the backend; null until the user next logs in
   * (absent on an older backend). */
  phone?: string | null;
  role: 'ASPIRANT' | 'MENTOR' | 'ADMIN';
  verificationStatus: string;
  /** Onboarding never finished (absent on an older backend). */
  profileIncomplete?: boolean;
  isActive: boolean;
  isBanned: boolean;
  /** The official Uniscope account (absent on an older backend). */
  isOfficial?: boolean;
  lastActiveAt: string | null;
  createdAt: string;
  updatedAt: string;
  deletedAt: string | null;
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
    upiId: string | null;
    isMentorAvailable: boolean;
    isMentorAvailableRaw: boolean;
    availabilitySetAt: string | null;
    pricePerMinuteMinor: number | null;
    freeChatsRemaining: number;
    freeCallSecondsRemaining: number;
    createdAt: string;
    updatedAt: string;
  } | null;
  wallet: { balanceMinor: number } | null;
  verificationRequests: Array<{
    id: string;
    documentType: string;
    status: string;
    reviewNote: string | null;
    reviewerName: string | null;
    universityName: string | null;
    universityId?: string | null;
    hasDocument: boolean;
    submittedAt: string | null;
    reviewedAt: string | null;
    createdAt: string;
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

const VERIFICATION_COLORS: Record<string, string> = {
  VERIFIED: 'bg-emerald-100 dark:bg-emerald-500/15 text-emerald-700 dark:text-emerald-400',
  SUBMITTED: 'bg-amber-100 dark:bg-amber-500/15 text-amber-700 dark:text-amber-400',
  UNDER_REVIEW: 'bg-amber-100 dark:bg-amber-500/15 text-amber-700 dark:text-amber-400',
  REJECTED: 'bg-red-100 dark:bg-red-500/15 text-red-700 dark:text-red-400',
  SUSPENDED: 'bg-red-100 dark:bg-red-500/15 text-red-700 dark:text-red-400',
  DRAFT: 'bg-zinc-100 dark:bg-zinc-800 text-zinc-600 dark:text-zinc-300',
};

const DOCUMENT_TYPE_LABELS: Record<string, string> = {
  STUDENT_ID: 'Student ID card',
  STUDENT_PORTAL_SCREENSHOT: 'Student portal screenshot',
  DEGREE_CERTIFICATE: 'Degree certificate',
  NMC_REGISTRATION: 'Registration certificate',
};

function fmtDate(value: string | null | undefined): string {
  if (!value) return '—';
  return new Date(value).toLocaleString();
}

function fmtDateOnly(value: string | null | undefined): string {
  if (!value) return '—';
  return new Date(value).toLocaleDateString();
}

function ageFrom(dob: string | null): string {
  if (!dob) return '';
  const d = new Date(dob);
  if (Number.isNaN(d.getTime())) return '';
  const now = new Date();
  let age = now.getFullYear() - d.getFullYear();
  const m = now.getMonth() - d.getMonth();
  if (m < 0 || (m === 0 && now.getDate() < d.getDate())) age--;
  return age > 0 && age < 120 ? ` (age ${age})` : '';
}

/** Renders an activity count as a link to the actual filtered list —
 * "34" on its own told an admin nothing they could act on; this shows the
 * real rows instead. A zero count still links (an empty filtered list is a
 * legitimate answer), just muted so it doesn't read as actionable. */
function ActivityLink({ count, href }: { count: number; href: string }) {
  return (
    <Link
      href={href}
      className={
        count > 0
          ? 'font-medium text-zinc-900 dark:text-zinc-100 underline decoration-zinc-300 underline-offset-2 hover:decoration-zinc-600'
          : 'text-zinc-400 dark:text-zinc-500 underline decoration-zinc-200 dark:decoration-zinc-700 underline-offset-2 hover:decoration-zinc-400'
      }
    >
      {count}
    </Link>
  );
}

function Field({ label, value }: { label: string; value: React.ReactNode }) {
  const empty =
    value === null ||
    value === undefined ||
    value === '' ||
    (Array.isArray(value) && value.length === 0);
  return (
    <div>
      <p className="text-xs font-medium uppercase tracking-wide text-zinc-400 dark:text-zinc-500">{label}</p>
      <p className="mt-0.5 text-sm text-zinc-800 dark:text-zinc-100">
        {empty ? <span className="text-zinc-300 dark:text-zinc-600">—</span> : value}
      </p>
    </div>
  );
}

function Section({
  title,
  children,
}: {
  title: string;
  children: React.ReactNode;
}) {
  return (
    <section className="rounded-lg border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 p-5">
      <h2 className="mb-4 text-sm font-semibold text-zinc-900 dark:text-zinc-100">{title}</h2>
      <div className="grid grid-cols-2 gap-x-6 gap-y-4 sm:grid-cols-3">{children}</div>
    </section>
  );
}

export default async function UserDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;

  const [email, user, ledger] = await Promise.all([
    getAdminEmail(),
    backendFetch<AdminUserDetail>(`/users/${id}`).catch((e) => {
      if (e instanceof BackendApiError && e.status === 404) return null;
      throw e;
    }),
    backendFetch<LedgerPage>(`/wallet/admin/${id}/ledger?limit=15`).catch(
      () => null,
    ),
  ]);

  if (!user) notFound();

  const p = user.profile;
  const balanceMinor = user.wallet?.balanceMinor ?? 0;
  const freeCallMins = p ? Math.floor(p.freeCallSecondsRemaining / 60) : 0;
  const freeCallSecs = p ? p.freeCallSecondsRemaining % 60 : 0;

  return (
    <DashboardShell title={user.displayName} email={email}>
      <Link
        href="/dashboard/users"
        className="mb-4 inline-block text-sm text-zinc-500 dark:text-zinc-400 hover:text-zinc-800 dark:hover:text-zinc-100"
      >
        ← Back to users
      </Link>

      {/* Header */}
      <div className="mb-6 flex flex-wrap items-start justify-between gap-4 rounded-lg border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 p-5">
        <div className="flex items-start gap-4">
          {user.avatarUrl ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img
              src={user.avatarUrl}
              alt=""
              className="h-16 w-16 rounded-full border border-zinc-200 dark:border-zinc-800 bg-zinc-50 dark:bg-zinc-800/60"
            />
          ) : (
            <div className="flex h-16 w-16 items-center justify-center rounded-full border border-zinc-200 dark:border-zinc-800 bg-zinc-100 dark:bg-zinc-800 text-lg font-semibold text-zinc-400 dark:text-zinc-500">
              {user.displayName.slice(0, 2).toUpperCase()}
            </div>
          )}
          <div>
            <div className="flex flex-wrap items-center gap-2">
              <p className="text-lg font-semibold text-zinc-900 dark:text-zinc-100">{user.displayName}</p>
              <span className="rounded-full bg-zinc-100 dark:bg-zinc-800 px-2 py-0.5 text-xs font-medium text-zinc-600 dark:text-zinc-300">
                {user.role}
              </span>
              <span
                className={`rounded-full px-2 py-0.5 text-xs font-medium ${
                  (accountStatus(user).raw
                    ? VERIFICATION_COLORS[user.verificationStatus]
                    : undefined) ?? 'bg-zinc-100 dark:bg-zinc-800 text-zinc-600 dark:text-zinc-300'
                }`}
              >
                {accountStatus(user).label}
              </span>
              {user.isOfficial && (
                <span className="rounded-full bg-teal-100 dark:bg-teal-500/15 px-2 py-0.5 text-xs font-medium text-teal-700 dark:text-teal-300">
                  Official Uniscope account
                </span>
              )}
              {user.isBanned && (
                <span className="rounded-full bg-red-100 dark:bg-red-500/15 px-2 py-0.5 text-xs font-medium text-red-700 dark:text-red-400">
                  Banned
                </span>
              )}
              {!user.isActive && !user.isBanned && (
                <span className="rounded-full bg-zinc-200 dark:bg-zinc-700 px-2 py-0.5 text-xs font-medium text-zinc-600 dark:text-zinc-300">
                  Deleted account
                </span>
              )}
            </div>
            {user.realName && (
              <p className="mt-1 text-sm text-zinc-600 dark:text-zinc-300">
                Real name: <span className="font-medium text-zinc-900 dark:text-zinc-100">{user.realName}</span>
              </p>
            )}
            {user.phone && (
              <p className="mt-1 text-sm text-zinc-600 dark:text-zinc-300">
                Mobile: <span className="font-medium text-zinc-900 dark:text-zinc-100">{user.phone}</span>
              </p>
            )}
            <p className="mt-1 text-xs text-zinc-400 dark:text-zinc-500">
              Joined {fmtDate(user.createdAt)} · Last active {fmtDate(user.lastActiveAt)}
            </p>
            <p className="mt-0.5 font-mono text-xs text-zinc-300 dark:text-zinc-600">{user.id}</p>
          </div>
        </div>
        {user.role !== 'ADMIN' && (
          <div className="flex flex-col items-end gap-2">
            <OfficialToggle userId={user.id} isOfficial={user.isOfficial ?? false} />
            <BanToggle userId={user.id} isBanned={user.isBanned} />
          </div>
        )}
      </div>

      <div className="flex flex-col gap-4">
        {p && user.role !== 'ADMIN' && (
          <EditUserPanel
            key={user.updatedAt}
            user={{
              id: user.id,
              displayName: user.displayName,
              role: user.role,
              verificationStatus: user.verificationStatus,
              realName: user.realName,
              dateOfBirth: p.dateOfBirth,
              gender: p.gender,
              state: p.state,
              city: p.city,
              qualification: p.qualification,
              stream: p.stream,
              specialization: p.specialization,
              courseInterested: p.courseInterested,
              yearOfStudy: p.yearOfStudy,
              graduationYear: p.graduationYear,
              yearInfoPrivate: p.yearInfoPrivate,
              bio: p.bio,
              specialty: p.specialty,
              languages: p.languages,
              availableDays: p.availableDays,
              goals: p.goals,
              preferredLanguage: p.preferredLanguage,
              preferredMentorshipTiming: p.preferredMentorshipTiming,
              isMentorAvailable: p.isMentorAvailableRaw,
              freeChatsRemaining: p.freeChatsRemaining,
              freeCallSecondsRemaining: p.freeCallSecondsRemaining,
            }}
          />
        )}

        <Section title="Identity">
          <Field label="Display name / alias" value={user.displayName} />
          <Field label="Real name" value={user.realName} />
          <Field
            label="Mobile number"
            value={
              user.phone === undefined
                ? null
                : (user.phone ?? (
                    <span className="text-xs text-zinc-400 dark:text-zinc-500">
                      Not available yet — it appears after the user’s next login
                    </span>
                  ))
            }
          />
          <Field
            label="Date of birth"
            value={p?.dateOfBirth ? `${fmtDateOnly(p.dateOfBirth)}${ageFrom(p.dateOfBirth)}` : null}
          />
          <Field label="Gender" value={p?.gender} />
        </Section>

        <Section title="Location">
          <Field label="State" value={p?.state} />
          <Field label="City" value={p?.city} />
        </Section>

        <Section title="Academic">
          <Field
            label="College / University"
            value={
              p?.university ? (
                <Link
                  href={`/dashboard/universities/${p.university.id}`}
                  className="text-zinc-900 dark:text-zinc-100 underline decoration-zinc-300 underline-offset-2 hover:decoration-zinc-600"
                >
                  {p.university.name}
                </Link>
              ) : null
            }
          />
          <Field label="Stream / Field" value={p?.stream} />
          <Field label="Qualification / Degree" value={p?.qualification} />
          <Field label="Specialization" value={p?.specialization} />
          <Field label="Course interested" value={p?.courseInterested} />
          <Field
            label="Year of study"
            value={p?.yearOfStudy ? `Year ${p.yearOfStudy}` : null}
          />
          <Field label="Graduation year" value={p?.graduationYear} />
          <Field
            label="Year info private"
            value={p ? (p.yearInfoPrivate ? 'Yes' : 'No') : null}
          />
          <Field label="Goals / target exams" value={p?.goals.join(', ')} />
        </Section>

        <Section title="Preferences">
          <Field label="Preferred language" value={p?.preferredLanguage} />
          <Field label="Preferred mentorship timing" value={p?.preferredMentorshipTiming} />
        </Section>

        <Section title="Mentor profile">
          <Field
            label="Accepting call bookings"
            value={
              p
                ? p.isMentorAvailable
                  ? 'Yes'
                  : p.isMentorAvailableRaw
                    ? 'Toggle on, but expired (24h)'
                    : 'No'
                : null
            }
          />
          <Field label="Availability set at" value={fmtDate(p?.availabilitySetAt)} />
          <Field
            label="Rate per minute"
            value={
              p?.pricePerMinuteMinor != null
                ? `₹${(p.pricePerMinuteMinor / 100).toFixed(2)}`
                : null
            }
          />
          <Field label="Specialty" value={p?.specialty} />
          <Field label="Languages spoken" value={p?.languages.join(', ')} />
          <Field label="Available days" value={p?.availableDays.join(', ')} />
          <Field label="Payout UPI ID" value={p?.upiId} />
          <div className="col-span-2 sm:col-span-3">
            <Field label="Bio" value={p?.bio} />
          </div>
        </Section>

        <WalletPanel
          userId={user.id}
          initialBalanceMinor={ledger?.balanceMinor ?? balanceMinor}
          initialEntries={ledger?.data ?? []}
          initialCursor={ledger?.nextCursor ?? null}
        />

        <Section title="Free tier">
          <Field
            label="Free chats remaining"
            value={p ? String(p.freeChatsRemaining) : null}
          />
          <Field
            label="Free call time remaining"
            value={p ? `${freeCallMins}m ${freeCallSecs}s` : null}
          />
        </Section>

        <Section title="Activity">
          <Field
            label="Sessions as aspirant"
            value={
              <ActivityLink
                count={user.activity.sessionsAsAspirant}
                href={`/dashboard/sessions?userId=${user.id}&userName=${encodeURIComponent(user.displayName)}`}
              />
            }
          />
          <Field
            label="Sessions as mentor"
            value={
              <ActivityLink
                count={user.activity.sessionsAsMentor}
                href={`/dashboard/sessions?userId=${user.id}&userName=${encodeURIComponent(user.displayName)}`}
              />
            }
          />
          <Field
            label="Reports filed by user"
            value={
              <ActivityLink
                count={user.activity.reportsFiled}
                href={`/dashboard/moderation?reporterId=${user.id}&userName=${encodeURIComponent(user.displayName)}`}
              />
            }
          />
          <Field
            label="Reports against user"
            value={
              <ActivityLink
                count={user.activity.reportsAgainst}
                href={`/dashboard/moderation?targetUserId=${user.id}&userName=${encodeURIComponent(user.displayName)}`}
              />
            }
          />
          <Field
            label="Mentor reviews received"
            value={
              <ActivityLink
                count={user.activity.mentorReviewsReceived}
                href={`/dashboard/reviews?type=mentor&subjectId=${user.id}&userName=${encodeURIComponent(user.displayName)}`}
              />
            }
          />
          <Field
            label="College reviews written"
            value={
              <ActivityLink
                count={user.activity.universityReviewsWritten}
                href={`/dashboard/reviews?type=university&authorId=${user.id}&userName=${encodeURIComponent(user.displayName)}`}
              />
            }
          />
        </Section>

        <section className="rounded-lg border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 p-5">
          <h2 className="mb-4 text-sm font-semibold text-zinc-900 dark:text-zinc-100">
            Verification requests ({user.verificationRequests.length})
          </h2>
          {user.verificationRequests.length === 0 ? (
            <p className="text-sm text-zinc-400 dark:text-zinc-500">No verification requests submitted.</p>
          ) : (
            <div className="flex flex-col gap-4">
              {user.verificationRequests.map((r) => (
                <div key={r.id} className="rounded-lg border border-zinc-100 dark:border-zinc-800 bg-zinc-50 dark:bg-zinc-800/60 p-4">
                  <div className="flex flex-wrap items-center gap-2">
                    <span
                      className={`rounded-full px-2 py-0.5 text-xs font-medium ${
                        VERIFICATION_COLORS[r.status] ?? 'bg-zinc-100 dark:bg-zinc-800 text-zinc-600 dark:text-zinc-300'
                      }`}
                    >
                      {r.status}
                    </span>
                    <span className="text-sm font-medium text-zinc-800 dark:text-zinc-100">
                      {DOCUMENT_TYPE_LABELS[r.documentType] ?? r.documentType}
                    </span>
                    <span className="text-sm text-zinc-500 dark:text-zinc-400">
                      {r.universityName && r.universityId ? (
                        <Link
                          href={`/dashboard/universities/${r.universityId}`}
                          className="underline decoration-zinc-300 underline-offset-2 hover:decoration-zinc-600"
                        >
                          {r.universityName}
                        </Link>
                      ) : (
                        (r.universityName ?? '—')
                      )}
                    </span>
                  </div>
                  <div className="mt-2 grid grid-cols-2 gap-x-6 gap-y-2 sm:grid-cols-3">
                    <Field label="Submitted" value={fmtDate(r.submittedAt)} />
                    <Field label="Reviewed" value={fmtDate(r.reviewedAt)} />
                    <Field label="Reviewer" value={r.reviewerName} />
                    <div className="col-span-2 sm:col-span-3">
                      <Field label="Review note" value={r.reviewNote} />
                    </div>
                  </div>
                  {r.hasDocument && (
                    <div className="mt-3">
                      <VerificationDocButton requestId={r.id} />
                    </div>
                  )}
                </div>
              ))}
            </div>
          )}
        </section>

        <Section title="Record metadata">
          <Field label="User ID" value={<span className="font-mono text-xs">{user.id}</span>} />
          <Field label="Account created" value={fmtDate(user.createdAt)} />
          <Field label="Account updated" value={fmtDate(user.updatedAt)} />
          <Field label="Profile created" value={fmtDate(p?.createdAt)} />
          <Field label="Profile updated" value={fmtDate(p?.updatedAt)} />
          <Field label="Deleted at" value={fmtDate(user.deletedAt)} />
        </Section>

        {user.role !== 'ADMIN' && (
          <DangerZone
            userId={user.id}
            displayName={user.displayName}
            alreadyErased={user.displayName.startsWith('deleted_user_')}
          />
        )}
      </div>
    </DashboardShell>
  );
}
