import Link from 'next/link';
import { Badge } from '../../../components/ui';

/** Shared by the Referrals list and detail pages. */

type Tone = 'neutral' | 'success' | 'warning' | 'danger' | 'info';

export interface Party {
  id: string;
  displayName: string;
  uniqueId: string | null;
  role: 'ASPIRANT' | 'MENTOR' | 'ADMIN';
  verificationStatus: string;
}

export interface ReferralItem {
  id: string;
  code: string;
  status: 'PENDING' | 'ON_HOLD' | 'REWARDED' | 'LIMIT_REACHED' | 'NOT_ELIGIBLE' | 'CANCELLED';
  rewardMinor: number | null;
  createdAt: string;
  rewardedAt: string | null;
  referrer: Party;
  invitee: Party;
}

export const STATUS: Record<ReferralItem['status'], { label: string; tone: Tone }> = {
  PENDING: { label: 'Awaiting verification', tone: 'warning' },
  ON_HOLD: { label: 'On hold', tone: 'neutral' },
  REWARDED: { label: 'Rewarded', tone: 'success' },
  LIMIT_REACHED: { label: 'Limit reached', tone: 'info' },
  NOT_ELIGIBLE: { label: 'Not eligible', tone: 'neutral' },
  CANCELLED: { label: 'Cancelled', tone: 'danger' },
};

export const rupees = (minor: number) => `₹${(minor / 100).toLocaleString('en-IN')}`;
export const uniminutes = (minor: number) => `${minor / 1000} Uniminutes`;

/** Mentors are paid ₹ into their wallet; aspirants get Uniminutes. */
export const rewardLabel = (minor: number, referrerRole: Party['role']) =>
  referrerRole === 'MENTOR' ? rupees(minor) : uniminutes(minor);

export const date = (iso: string) =>
  new Date(iso).toLocaleDateString('en-IN', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    timeZone: 'Asia/Kolkata',
  });

export const dateTime = (iso: string) =>
  new Date(iso).toLocaleString('en-IN', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    hour: 'numeric',
    minute: '2-digit',
    timeZone: 'Asia/Kolkata',
  });

/** A short line saying where an invited mentor is stuck (or when they were
 * paid), shown under the status badge in the list. */
export function stageNote(
  r: ReferralItem,
): { text: string; reviewLink?: boolean } | null {
  const v = r.invitee.verificationStatus;
  switch (r.status) {
    case 'PENDING':
      if (v === 'SUBMITTED' || v === 'UNDER_REVIEW') {
        return { text: 'College ID sent, in review', reviewLink: true };
      }
      if (v === 'REJECTED') return { text: 'College ID was rejected' };
      if (v === 'SUSPENDED') return { text: 'Account suspended' };
      return { text: 'College ID not sent yet' };
    case 'REWARDED':
      return r.rewardedAt ? { text: `Paid ${date(r.rewardedAt)}` } : null;
    case 'LIMIT_REACHED':
      return { text: 'Monthly limit reached, not paid' };
    case 'NOT_ELIGIBLE':
      return { text: 'Verified, but not a PG mentor. No reward' };
    default:
      return null;
  }
}

/** One person in a table cell: name (links to their user page) and, under
 * it, their ID and role on a single quiet line. */
export function PersonLine({ p, sub }: { p: Party; sub?: string }) {
  return (
    <div className="min-w-0">
      <Link
        href={`/dashboard/users/${p.id}`}
        className="font-medium text-zinc-900 hover:underline dark:text-zinc-100"
      >
        {p.displayName}
      </Link>
      <p className="mt-0.5 text-xs text-zinc-500 dark:text-zinc-400">
        {sub ?? `${p.uniqueId ?? 'No ID yet'} · ${p.role === 'MENTOR' ? 'Mentor' : 'Aspirant'}`}
      </p>
    </div>
  );
}

export function PartyCell({ p }: { p: Party }) {
  return (
    <div className="min-w-0">
      <Link
        href={`/dashboard/users/${p.id}`}
        className="font-medium text-zinc-900 hover:underline dark:text-zinc-100"
      >
        {p.displayName}
      </Link>
      <div className="mt-0.5 flex flex-wrap items-center gap-1.5 text-xs text-zinc-500 dark:text-zinc-400">
        <span className="font-mono">{p.uniqueId ?? 'no ID'}</span>
        <Badge tone={p.role === 'MENTOR' ? 'info' : 'neutral'}>
          {p.role === 'MENTOR' ? 'Mentor' : 'Aspirant'}
        </Badge>
      </div>
    </div>
  );
}
