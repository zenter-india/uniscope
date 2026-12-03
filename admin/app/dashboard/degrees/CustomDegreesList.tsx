'use client';

import { useEffect, useState, useTransition } from 'react';
import { InfiniteList } from '../../../components/InfiniteList';
import { Badge, Button, Card, fieldClass } from '../../../components/ui';
import { toast } from '../../../lib/toast';
import {
  loadCustomDegrees,
  loadExistingDegrees,
  reviewCustomDegree,
  type CustomDegree,
  type CustomDegreeStatus,
} from './actions';

const STATUS_TONE: Record<CustomDegreeStatus, 'warning' | 'success' | 'danger'> = {
  PENDING: 'warning',
  APPROVED: 'success',
  REJECTED: 'danger',
};

const STATUS_LABEL: Record<CustomDegreeStatus, string> = {
  PENDING: 'Pending',
  APPROVED: 'Approved',
  REJECTED: 'Rejected',
};

// The app's own streams — a degree is shown under exactly one of these.
// Matches CUSTOM_DEGREE_STREAMS in the backend ("Others" is only the parking
// place for a degree someone typed under a stream of their own).
const STREAMS = [
  'Medical',
  'Dental',
  'Engineering',
  'Arts & Humanities',
  'Commerce & Business',
  'Law',
  'Design',
];

/** A degree whose stream is still "Others" has no real stream yet. */
const isParked = (stream: string) => !STREAMS.includes(stream);

export function CustomDegreesList({
  status,
  initialItems,
  initialCursor,
}: {
  status: CustomDegreeStatus;
  initialItems: CustomDegree[];
  initialCursor: string | null;
}) {
  return (
    <InfiniteList
      autoLoad
      initialItems={initialItems}
      initialCursor={initialCursor}
      loadMore={(cursor) => loadCustomDegrees(status, cursor)}
      renderItem={(degree) => <DegreeCard key={degree.id} degree={degree} />}
      emptyText={`No ${STATUS_LABEL[status].toLowerCase()} degrees.`}
      emptyIcon="building"
    />
  );
}

function DegreeCard({ degree }: { degree: CustomDegree }) {
  const [row, setRow] = useState(degree);
  const [name, setName] = useState(degree.name);
  // Empty while the degree is still parked under "Others" — the admin must pick.
  const [stream, setStream] = useState(isParked(degree.stream) ? '' : degree.stream);
  const [error, setError] = useState<string | null>(null);
  // Courses the chosen stream already has, and the one the admin says this is.
  const [fetched, setFetched] = useState<{ stream: string; names: string[] } | null>(null);
  const [sameAs, setSameAs] = useState('');
  const [isPending, startTransition] = useTransition();

  useEffect(() => {
    if (stream === '' || row.status === 'APPROVED') return;
    let live = true;
    loadExistingDegrees(stream).then((names) => {
      if (live) setFetched({ stream, names });
    });
    return () => {
      live = false;
    };
  }, [stream, row.status]);
  const existing =
    fetched && fetched.stream === stream && row.status !== 'APPROVED' ? fetched.names : [];

  const streamChanged = stream !== '' && stream !== row.stream;
  const changed = name.trim() !== row.name || streamChanged;

  const pickExisting = (value: string) => {
    setSameAs(value);
    if (value) setName(value);
  };

  const apply = (status: CustomDegreeStatus) => {
    setError(null);
    if (status === 'APPROVED' && stream === '') {
      const message = 'Choose the stream this degree belongs to first.';
      setError(message);
      toast.error(message);
      return;
    }
    startTransition(async () => {
      const trimmed = name.trim();
      const res = await reviewCustomDegree(
        row.id,
        status,
        // A duplicate keeps its own spelling; only a real rename is sent.
        !sameAs && trimmed && trimmed !== row.name ? trimmed : undefined,
        streamChanged ? stream : undefined,
      );
      if (!res.ok) {
        setError(res.error);
        toast.error(res.error);
        return;
      }
      setRow(res.degree);
      setName(res.degree.name);
      setStream(isParked(res.degree.stream) ? '' : res.degree.stream);
      toast.success(
        status === 'APPROVED'
          ? `"${res.degree.name}" approved under ${res.degree.stream} — it will show for everyone next time.`
          : status === 'REJECTED'
            ? `"${res.degree.name}" rejected.`
            : `"${res.degree.name}" moved back to pending.`,
      );
    });
  };

  return (
    <Card className="p-4">
      <div className="flex flex-wrap items-center gap-2">
        <Badge tone={STATUS_TONE[row.status]}>{STATUS_LABEL[row.status]}</Badge>
        <Badge>{isParked(row.stream) ? 'Stream not chosen yet' : row.stream}</Badge>
        {row.requestedStream && (
          <span className="text-xs text-zinc-500 dark:text-zinc-400">
            they typed the stream: <strong>{row.requestedStream}</strong>
          </span>
        )}
        <span className="text-xs text-zinc-500 dark:text-zinc-400">
          typed {row.submissionCount} time{row.submissionCount === 1 ? '' : 's'}
        </span>
        <span className="ml-auto text-xs text-zinc-400 dark:text-zinc-500">
          first seen {new Date(row.createdAt).toLocaleDateString()}
          {row.reviewedAt ? ` · reviewed ${new Date(row.reviewedAt).toLocaleDateString()}` : ''}
        </span>
      </div>

      <div className="mt-3 flex flex-col gap-2 sm:flex-row sm:items-center">
        <input
          value={name}
          onChange={(e) => setName(e.target.value)}
          maxLength={50}
          aria-label="Degree name shown to users"
          className={`${fieldClass} sm:max-w-sm`}
        />
        <select
          value={stream}
          onChange={(e) => {
            setStream(e.target.value);
            setSameAs('');
          }}
          aria-label="Stream this degree is shown under"
          className={`${fieldClass} sm:max-w-[14rem]`}
        >
          {stream === '' && (
            <option value="" disabled>
              Choose a stream…
            </option>
          )}
          {STREAMS.map((s) => (
            <option key={s} value={s}>
              {s}
            </option>
          ))}
        </select>
        {row.status !== 'APPROVED' && existing.length > 0 && (
          <select
            value={sameAs}
            onChange={(e) => pickExisting(e.target.value)}
            aria-label="Already in the list? Pick the existing course"
            className={`${fieldClass} sm:max-w-[14rem]`}
          >
            <option value="">Already in the list?</option>
            {existing.map((n) => (
              <option key={n} value={n}>
                {n}
              </option>
            ))}
          </select>
        )}
        <div className="flex flex-wrap gap-2">
          {sameAs && row.status !== 'REJECTED' && (
            <Button size="sm" variant="danger" onClick={() => apply('REJECTED')} disabled={isPending}>
              {isPending ? 'Saving…' : 'Duplicate of existing'}
            </Button>
          )}
          {!sameAs && row.status !== 'APPROVED' && (
            <Button
              size="sm"
              variant="successSolid"
              onClick={() => apply('APPROVED')}
              disabled={isPending}
            >
              {isPending ? 'Saving…' : 'Approve'}
            </Button>
          )}
          {row.status === 'APPROVED' && changed && (
            <Button size="sm" variant="primary" onClick={() => apply('APPROVED')} disabled={isPending}>
              Save changes
            </Button>
          )}
          {!sameAs && row.status !== 'REJECTED' && (
            <Button size="sm" variant="danger" onClick={() => apply('REJECTED')} disabled={isPending}>
              Reject
            </Button>
          )}
          {row.status !== 'PENDING' && (
            <Button size="sm" onClick={() => apply('PENDING')} disabled={isPending}>
              Back to pending
            </Button>
          )}
        </div>
      </div>
      {error && <p className="mt-2 text-xs text-red-600 dark:text-red-400">{error}</p>}
    </Card>
  );
}
