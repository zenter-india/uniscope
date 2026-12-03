import Link from 'next/link';
import { backendFetch } from '../../../../lib/backend';
import { getAdminEmail } from '../../../../lib/adminAuth';
import { Badge, Card, EmptyState } from '../../../../components/ui';
import { Icon } from '../../../../components/icons';
import { DashboardShell } from '../../DashboardShell';
import { CancelReferral } from '../CancelReferral';
import {
  date,
  dateTime,
  PartyCell,
  rewardLabel,
  STATUS,
  type ReferralItem,
} from '../shared';

/** UNI-43 — one referral: both people, the reward, and a timeline of what
 * happened (signed up → code added → ID sent → verified → paid). */

interface ReferralDetail extends ReferralItem {
  inviteeDegree: string | null;
  inviteeLevel: 'PG' | 'NOT_PG' | 'UNKNOWN';
  ledgerEntryId: string | null;
  cancelNote: string | null;
  cancelledAt: string | null;
  events: { at: string; kind: string; text: string }[];
}

const EVENT_STYLE: Record<string, string> = {
  signup: 'bg-zinc-400',
  code: 'bg-blue-500',
  id_sent: 'bg-amber-500',
  verified: 'bg-emerald-500',
  rejected: 'bg-red-500',
  paid: 'bg-emerald-600',
  nudge: 'bg-sky-500',
  cancelled: 'bg-red-600',
};

export default async function ReferralDetailPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const [email, r] = await Promise.all([
    getAdminEmail(),
    backendFetch<ReferralDetail>(`/admin/referrals/${encodeURIComponent(id)}`).catch(() => null),
  ]);

  return (
    <DashboardShell title="Referral" email={email}>
      <Link
        href="/dashboard/referrals"
        className="mb-4 inline-flex items-center gap-1 text-sm font-medium text-zinc-600 hover:underline dark:text-zinc-400"
      >
        <Icon.chevronLeft className="h-4 w-4" />
        All referrals
      </Link>

      {!r ? (
        <EmptyState icon="gift">This referral doesn&apos;t exist, or couldn&apos;t be loaded.</EmptyState>
      ) : (
        <div className="grid gap-5 lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)]">
          <div className="space-y-4">
            <Card className="p-5">
              <div className="flex flex-wrap items-center gap-2">
                <h2 className="text-lg font-semibold text-zinc-900 dark:text-zinc-100">
                  {r.referrer.displayName} → {r.invitee.displayName}
                </h2>
                <Badge tone={STATUS[r.status].tone}>{STATUS[r.status].label}</Badge>
              </div>
              <dl className="mt-4 grid grid-cols-2 gap-x-4 gap-y-3 text-sm">
                <div>
                  <dt className="text-xs text-zinc-500 dark:text-zinc-400">Code used</dt>
                  <dd className="font-mono text-zinc-900 dark:text-zinc-100">{r.code}</dd>
                </div>
                <div>
                  <dt className="text-xs text-zinc-500 dark:text-zinc-400">Joined</dt>
                  <dd className="text-zinc-900 dark:text-zinc-100">{date(r.createdAt)}</dd>
                </div>
                <div>
                  <dt className="text-xs text-zinc-500 dark:text-zinc-400">Reward</dt>
                  <dd className="text-zinc-900 dark:text-zinc-100">
                    {r.rewardMinor != null
                      ? rewardLabel(r.rewardMinor, r.referrer.role)
                      : 'Not paid'}
                  </dd>
                </div>
                <div>
                  <dt className="text-xs text-zinc-500 dark:text-zinc-400">Paid on</dt>
                  <dd className="text-zinc-900 dark:text-zinc-100">
                    {r.rewardedAt ? dateTime(r.rewardedAt) : '—'}
                  </dd>
                </div>
              </dl>
            </Card>

            <div className="grid gap-4 sm:grid-cols-2">
              <Card className="p-4">
                <p className="mb-2 text-xs font-medium uppercase tracking-wide text-zinc-500 dark:text-zinc-400">
                  Invited by
                </p>
                <PartyCell p={r.referrer} />
              </Card>
              <Card className="p-4">
                <p className="mb-2 text-xs font-medium uppercase tracking-wide text-zinc-500 dark:text-zinc-400">
                  Invited mentor
                </p>
                <PartyCell p={r.invitee} />
                <p className="mt-2 text-xs text-zinc-500 dark:text-zinc-400">
                  Verification: {r.invitee.verificationStatus.toLowerCase().replace('_', ' ')}
                </p>
                <p className="mt-1 text-xs text-zinc-500 dark:text-zinc-400">
                  Degree: {r.inviteeDegree ?? 'not given'}
                  {r.inviteeLevel === 'PG' && ' (PG)'}
                  {r.inviteeLevel === 'NOT_PG' && ' (not PG)'}
                </p>
              </Card>
            </div>

            {r.status === 'CANCELLED' && (
              <Card className="border-red-200 bg-red-50 p-4 text-sm text-red-800 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-300">
                Cancelled{r.cancelledAt ? ` on ${dateTime(r.cancelledAt)}` : ''}
                {r.cancelNote ? `: ${r.cancelNote}` : ''}
              </Card>
            )}
            {r.status === 'LIMIT_REACHED' && (
              <Card className="p-4 text-sm text-zinc-700 dark:text-zinc-300">
                Not paid: {r.referrer.displayName} had already reached the monthly referral reward limit.
              </Card>
            )}
            {r.status === 'NOT_ELIGIBLE' && (
              <Card className="p-4 text-sm text-zinc-700 dark:text-zinc-300">
                Not paid: {r.invitee.displayName} was verified, but their degree
                {r.inviteeDegree ? ` (${r.inviteeDegree})` : ''} is not a PG degree. Only PG mentors
                earn a reward.
              </Card>
            )}
            {r.status !== 'CANCELLED' && (
              <CancelReferral
                id={r.id}
                paidLabel={
                  r.status === 'REWARDED' && r.rewardMinor != null
                    ? rewardLabel(r.rewardMinor, r.referrer.role)
                    : null
                }
              />
            )}
            {r.status === 'PENDING' && (
              <Card className="border-amber-200 bg-amber-50 p-4 text-sm text-amber-800 dark:border-amber-500/30 dark:bg-amber-500/10 dark:text-amber-300">
                {r.invitee.verificationStatus === 'DRAFT'
                  ? `${r.invitee.displayName} has not sent their college ID yet. `
                  : ''}
                The reward is paid automatically the moment {r.invitee.displayName} is approved in{' '}
                <Link href="/dashboard/verification" className="font-medium underline">
                  Verification
                </Link>
                , as long as they are a PG mentor. {r.invitee.displayName} also gets a ₹50 welcome bonus in their wallet.
              </Card>
            )}
          </div>

          <Card className="h-fit p-5">
            <h3 className="mb-4 text-sm font-semibold text-zinc-900 dark:text-zinc-100">Timeline</h3>
            <ol className="relative space-y-5 border-l border-zinc-200 pl-5 dark:border-zinc-800">
              {r.events.map((e, i) => (
                <li key={i} className="relative">
                  <span
                    className={`absolute -left-[26px] top-1 h-3 w-3 rounded-full ring-4 ring-white dark:ring-zinc-900 ${EVENT_STYLE[e.kind] ?? 'bg-zinc-400'}`}
                  />
                  <p className="text-sm text-zinc-900 dark:text-zinc-100">{e.text}</p>
                  <p className="text-xs text-zinc-500 dark:text-zinc-400">{dateTime(e.at)}</p>
                </li>
              ))}
            </ol>
            {r.ledgerEntryId && (
              <p className="mt-5 text-xs text-zinc-500 dark:text-zinc-400">
                Wallet entry <span className="font-mono">{r.ledgerEntryId}</span> (Referral reward).
              </p>
            )}
          </Card>
        </div>
      )}
    </DashboardShell>
  );
}
