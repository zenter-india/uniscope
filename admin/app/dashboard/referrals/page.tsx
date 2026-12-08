import Link from 'next/link';
import { backendFetch } from '../../../lib/backend';
import { getAdminEmail } from '../../../lib/adminAuth';
import {
  Badge,
  Button,
  ButtonLink,
  Card,
  EmptyState,
  FilterTabs,
  Input,
  Table,
} from '../../../components/ui';
import { Icon } from '../../../components/icons';
import { DashboardShell } from '../DashboardShell';
import {
  date,
  PersonLine,
  rewardLabel,
  rupees,
  stageNote,
  STATUS,
  uniminutes,
  type ReferralItem,
} from './shared';

/** UNI-43 Refer & Earn. Mentors invite mentors; when an invited mentor is
 * verified, the person who invited them is paid automatically. This page is
 * for watching it work and stepping in (cancel) when something looks wrong. */

interface TopReferrer {
  id: string;
  displayName: string;
  uniqueId: string | null;
  role: 'ASPIRANT' | 'MENTOR' | 'ADMIN';
  invited: number;
  rewarded: number;
  earnedMinor: number;
}
interface ReferralList {
  funnel: {
    pageViews: number;
    storeTaps: number;
    signedUp: number;
    mentorsVerified: number;
    rewarded: number;
  };
  summary: {
    total: number;
    thisWeek: number;
    pending: number;
    rewarded: number;
    limitReached: number;
    notEligible: number;
    cancelled: number;
    mentorsInvited: number;
    mentorsVerified: number;
    paidToMentorsMinor: number;
    paidToAspirantsMinor: number;
  };
  topReferrers: TopReferrer[];
  items: ReferralItem[];
}

const TABS = ['ALL', 'PENDING', 'REWARDED', 'LIMIT_REACHED', 'NOT_ELIGIBLE', 'CANCELLED'] as const;
type Tab = (typeof TABS)[number];
const TAB_LABEL: Record<Tab, string> = {
  ALL: 'All',
  PENDING: 'Waiting for verification',
  REWARDED: 'Paid',
  LIMIT_REACHED: 'Limit reached',
  NOT_ELIGIBLE: 'Not PG',
  CANCELLED: 'Cancelled',
};

/** One number with a small label, for the summary strip. */
function Figure({ label, value, hint }: { label: string; value: string; hint?: string }) {
  return (
    <div className="px-5 py-4">
      <p className="text-xs font-medium text-zinc-500 dark:text-zinc-400">{label}</p>
      <p className="mt-1 text-2xl font-semibold tracking-tight text-zinc-900 dark:text-zinc-100">{value}</p>
      {hint && <p className="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">{hint}</p>}
    </div>
  );
}

/** Invite page visits → store taps → sign-ups → verified → paid. Folded away
 * by default: it is for marketing questions, not day-to-day approvals. */
function Funnel({ f }: { f: ReferralList['funnel'] }) {
  const steps = [
    { label: 'Invite page visits', value: f.pageViews },
    { label: 'Store button taps', value: f.storeTaps },
    { label: 'Signed up with a code', value: f.signedUp },
    { label: 'Verified', value: f.mentorsVerified },
    { label: 'Paid', value: f.rewarded },
  ];
  return (
    <Card className="mt-3">
      <details className="group">
        <summary className="flex cursor-pointer list-none items-center justify-between px-5 py-3 text-sm font-medium text-zinc-700 dark:text-zinc-300">
          <span>
            Invite link funnel
            <span className="ml-2 font-normal text-zinc-500 dark:text-zinc-400">
              {f.pageViews} visits → {f.signedUp} sign-ups → {f.rewarded} paid
            </span>
          </span>
          <Icon.chevronRight className="h-4 w-4 text-zinc-400 transition-transform group-open:rotate-90" />
        </summary>
        <div className="grid grid-cols-2 gap-3 border-t border-zinc-100 p-4 dark:border-zinc-800 sm:grid-cols-5">
          {steps.map((s, i) => {
            const prev = i > 0 ? steps[i - 1].value : null;
            const pct = prev ? Math.round((s.value / prev) * 100) : null;
            return (
              <div key={s.label}>
                <p className="text-xs text-zinc-500 dark:text-zinc-400">{s.label}</p>
                <p className="mt-0.5 text-lg font-semibold text-zinc-900 dark:text-zinc-100">{s.value}</p>
                <p className="text-xs text-zinc-500 dark:text-zinc-400">
                  {pct == null ? (i === 0 ? 'all time' : '—') : `${pct}% of previous step`}
                </p>
              </div>
            );
          })}
        </div>
      </details>
    </Card>
  );
}

export default async function ReferralsPage({
  searchParams,
}: {
  searchParams: Promise<{ status?: string; q?: string; from?: string; to?: string }>;
}) {
  const sp = await searchParams;
  const status: Tab = TABS.includes(sp.status as Tab) ? (sp.status as Tab) : 'ALL';
  const isDay = (v?: string) => !!v && /^\d{4}-\d{2}-\d{2}$/.test(v);
  const from = isDay(sp.from) ? sp.from! : '';
  const to = isDay(sp.to) ? sp.to! : '';
  const q = sp.q?.trim() ?? '';

  /** The current filters as a query string, with overrides. */
  const qs = (over: Partial<Record<'status' | 'q' | 'from' | 'to', string>> = {}) => {
    const v = { status: status === 'ALL' ? '' : status, q, from, to, ...over };
    const p = new URLSearchParams();
    for (const [k, val] of Object.entries(v)) if (val && val !== 'ALL') p.set(k, val);
    const s = p.toString();
    return s ? `?${s}` : '';
  };
  const filtered = status !== 'ALL' || !!q || !!from || !!to;

  const [email, data] = await Promise.all([
    getAdminEmail(),
    backendFetch<ReferralList>(`/admin/referrals${qs()}`).catch(() => null),
  ]);

  const s = data?.summary;
  const verifiedPct =
    s && s.mentorsInvited > 0 ? Math.round((s.mentorsVerified / s.mentorsInvited) * 100) : null;

  // Tabs: always All / Waiting / Paid; the two rare ones only when they have
  // something in them (or are the one being viewed).
  const count: Record<Tab, number> = s
    ? {
        ALL: s.total,
        PENDING: s.pending,
        REWARDED: s.rewarded,
        LIMIT_REACHED: s.limitReached,
        NOT_ELIGIBLE: s.notEligible,
        CANCELLED: s.cancelled,
      }
    : { ALL: 0, PENDING: 0, REWARDED: 0, LIMIT_REACHED: 0, NOT_ELIGIBLE: 0, CANCELLED: 0 };
  const tabs = TABS.filter((t) => count[t] > 0 || t === 'ALL' || t === 'PENDING' || t === 'REWARDED' || t === status);

  const paidParts = s
    ? [
        s.paidToMentorsMinor > 0 ? rupees(s.paidToMentorsMinor) : null,
        s.paidToAspirantsMinor > 0 ? uniminutes(s.paidToAspirantsMinor) : null,
      ].filter(Boolean)
    : [];

  return (
    <DashboardShell title="Referrals" email={email}>
      {!data || !s ? (
        <EmptyState icon="alert">Couldn&apos;t load referrals. Check the backend is running.</EmptyState>
      ) : (
        <>
          <p className="mb-4 max-w-2xl text-sm text-zinc-500 dark:text-zinc-400">
            Mentors invite PG mentors. When an invited PG mentor is verified, the person who
            invited them is paid automatically: ₹50 to a mentor, 5 Uniminutes to an aspirant.
            A verified mentor who is not PG earns no reward.
          </p>

          <Card className="grid grid-cols-2 divide-zinc-100 dark:divide-zinc-800 md:grid-cols-4 md:divide-x">
            <Figure label="Referrals" value={String(s.total)} hint={`${s.thisWeek} in the last 7 days`} />
            <Figure
              label="Waiting for verification"
              value={String(s.pending)}
              hint={s.pending > 0 ? 'Open the Waiting tab' : 'Nothing waiting'}
            />
            <Figure
              label="Invited mentors verified"
              value={verifiedPct == null ? '—' : `${verifiedPct}%`}
              hint={`${s.mentorsVerified} of ${s.mentorsInvited}`}
            />
            <Figure
              label="Paid out"
              value={paidParts.length ? paidParts.join(' + ') : '₹0'}
              hint={`${s.rewarded} ${s.rewarded === 1 ? 'reward' : 'rewards'}`}
            />
          </Card>

          <Funnel f={data.funnel} />

          <div className="mb-3 mt-6 flex flex-wrap items-center justify-between gap-3">
            <FilterTabs
              items={tabs}
              current={status}
              hrefFor={(tab) => `/dashboard/referrals${qs({ status: tab })}`}
              labelFor={(t) => `${TAB_LABEL[t]} (${count[t]})`}
            />
            <a
              href={`/dashboard/referrals/export${qs()}`}
              className="inline-flex items-center gap-1.5 text-sm font-medium text-zinc-700 hover:underline dark:text-zinc-300"
            >
              <Icon.download className="h-4 w-4" />
              Export CSV
            </a>
          </div>

          <form
            action="/dashboard/referrals"
            className="mb-4 flex flex-wrap items-end gap-2"
          >
            {status !== 'ALL' && <input type="hidden" name="status" value={status} />}
            <label className="min-w-[220px] flex-1">
              <span className="mb-1 block text-xs text-zinc-500 dark:text-zinc-400">Search</span>
              <Input name="q" defaultValue={q} placeholder="Name or ID, of either person" />
            </label>
            <label>
              <span className="mb-1 block text-xs text-zinc-500 dark:text-zinc-400">Joined from</span>
              <Input type="date" name="from" defaultValue={from} />
            </label>
            <label>
              <span className="mb-1 block text-xs text-zinc-500 dark:text-zinc-400">to</span>
              <Input type="date" name="to" defaultValue={to} />
            </label>
            <Button type="submit" variant="primary">
              Search
            </Button>
            {filtered && <ButtonLink href="/dashboard/referrals">Clear</ButtonLink>}
          </form>

          {data.items.length === 0 ? (
            <EmptyState
              icon="gift"
              action={filtered ? <ButtonLink href="/dashboard/referrals">Clear filters</ButtonLink> : undefined}
            >
              {filtered
                ? 'No referrals match these filters.'
                : 'No referrals yet. They appear here when a mentor signs up with an invite code.'}
            </EmptyState>
          ) : (
            <Table
              head={
                <tr>
                  <Table.HeadCell>Invited mentor</Table.HeadCell>
                  <Table.HeadCell>Invited by</Table.HeadCell>
                  <Table.HeadCell>Status</Table.HeadCell>
                  <Table.HeadCell>Reward</Table.HeadCell>
                  <Table.HeadCell className="w-8" />
                </tr>
              }
            >
              {data.items.map((r) => {
                const note = stageNote(r);
                return (
                  <Table.Row key={r.id}>
                    <Table.Cell>
                      <PersonLine p={r.invitee} sub={`Joined ${date(r.createdAt)}`} />
                    </Table.Cell>
                    <Table.Cell>
                      <PersonLine p={r.referrer} />
                    </Table.Cell>
                    <Table.Cell>
                      <Badge tone={STATUS[r.status].tone}>{STATUS[r.status].label}</Badge>
                      {note && (
                        <p className="mt-1 text-xs text-zinc-500 dark:text-zinc-400">
                          {note.text}
                          {note.reviewLink && (
                            <>
                              {' · '}
                              <Link href="/dashboard/verification" className="font-medium underline">
                                Review
                              </Link>
                            </>
                          )}
                        </p>
                      )}
                    </Table.Cell>
                    <Table.Cell className="whitespace-nowrap">
                      {r.rewardMinor != null ? (
                        <span className="font-medium text-zinc-900 dark:text-zinc-100">
                          {rewardLabel(r.rewardMinor, r.referrer.role)}
                        </span>
                      ) : r.status === 'PENDING' ? (
                        <span className="text-zinc-500 dark:text-zinc-400">
                          {r.referrer.role === 'MENTOR' ? '₹50' : '5 Uniminutes'} + ₹50 for the invited mentor, when verified
                        </span>
                      ) : (
                        <span className="text-zinc-400">—</span>
                      )}
                    </Table.Cell>
                    <Table.Cell>
                      <Link
                        href={`/dashboard/referrals/${r.id}`}
                        className="inline-flex items-center gap-1 text-sm font-medium text-zinc-700 hover:underline dark:text-zinc-300"
                        aria-label={`Open referral: ${r.referrer.displayName} invited ${r.invitee.displayName}`}
                      >
                        Open
                        <Icon.chevronRight className="h-4 w-4" />
                      </Link>
                    </Table.Cell>
                  </Table.Row>
                );
              })}
            </Table>
          )}

          {data.topReferrers.length > 0 && (
            <Card className="mt-6 p-5">
              <h2 className="text-sm font-semibold text-zinc-900 dark:text-zinc-100">Top referrers</h2>
              <p className="mb-3 text-xs text-zinc-500 dark:text-zinc-400">
                By people invited, all time. Click a name to see only their referrals.
              </p>
              <ul className="grid gap-x-8 gap-y-3 sm:grid-cols-2 xl:grid-cols-3">
                {data.topReferrers.map((t) => (
                  <li key={t.id} className="flex items-baseline justify-between gap-3">
                    <div className="min-w-0">
                      <Link
                        href={`/dashboard/referrals${qs({ q: t.uniqueId ?? t.displayName, status: 'ALL' })}`}
                        className="block truncate text-sm font-medium text-zinc-900 hover:underline dark:text-zinc-100"
                      >
                        {t.displayName}
                      </Link>
                      <p className="text-xs text-zinc-500 dark:text-zinc-400">
                        {t.role === 'MENTOR' ? 'Mentor' : 'Aspirant'} · {t.invited} invited · {t.rewarded} paid
                      </p>
                    </div>
                    <span className="whitespace-nowrap text-sm font-medium text-zinc-900 dark:text-zinc-100">
                      {t.earnedMinor ? rewardLabel(t.earnedMinor, t.role) : '—'}
                    </span>
                  </li>
                ))}
              </ul>
            </Card>
          )}
        </>
      )}
    </DashboardShell>
  );
}
