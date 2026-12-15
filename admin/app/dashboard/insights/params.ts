// The filters of the Insights page, read from the page address. Shared by the
// page and the CSV export so both send the backend exactly the same, checked
// values (only known keys, each validated).

export const LIMITS = [10, 20, 30, 50, 100] as const;
export const RANGES = ['7', '30', '90', 'all'] as const;
export const KINDS = ['both', 'chat', 'call'] as const;
export const OUTCOMES = ['all', 'connected'] as const;
export const SORTS = ['total', 'people', 'chats', 'calls', 'connected', 'last'] as const;
export const ACCOUNT_TYPES = ['all', 'aspirant', 'mentor'] as const;
export const SIDES = ['mentors', 'aspirants'] as const;

export type Side = (typeof SIDES)[number];

export const RANGE_LABEL: Record<(typeof RANGES)[number], string> = {
  '7': 'Last 7 days',
  '30': 'Last 30 days',
  '90': 'Last 90 days',
  all: 'All time',
};
export const KIND_LABEL: Record<(typeof KINDS)[number], string> = {
  both: 'Chats and calls',
  chat: 'Chats only',
  call: 'Calls only',
};
export const OUTCOME_LABEL: Record<(typeof OUTCOMES)[number], string> = {
  all: 'Every request',
  connected: 'Only ones that went ahead',
};
export const SORT_LABEL: Record<(typeof SORTS)[number], string> = {
  total: 'Most requests',
  people: 'Most different people',
  chats: 'Most chats',
  calls: 'Most calls',
  connected: 'Most that went ahead',
  last: 'Most recent',
};
export const ACCOUNT_LABEL: Record<(typeof ACCOUNT_TYPES)[number], string> = {
  all: 'Aspirants and mentors',
  aspirant: 'Aspirants only',
  mentor: 'Mentors only',
};

export interface InsightsParams {
  side: Side;
  range: (typeof RANGES)[number];
  from?: string;
  to?: string;
  limit: (typeof LIMITS)[number];
  kind: (typeof KINDS)[number];
  outcome: (typeof OUTCOMES)[number];
  sort: (typeof SORTS)[number];
  q?: string;
  accountType: (typeof ACCOUNT_TYPES)[number];
  minRequests?: number;
  hasNumber: boolean;
  includeExcluded: boolean;
}

type Raw = Record<string, string | string[] | undefined>;

const one = (v: string | string[] | undefined) => (Array.isArray(v) ? v[0] : v);
const pick = <T extends string>(v: string | undefined, allowed: readonly T[], fallback: T): T =>
  allowed.includes(v as T) ? (v as T) : fallback;

function isRealDay(v: string | undefined): v is string {
  return (
    !!v &&
    /^\d{4}-\d{2}-\d{2}$/.test(v) &&
    new Date(`${v}T00:00:00Z`).toISOString().slice(0, 10) === v
  );
}

export function parseParams(raw: Raw): InsightsParams {
  const from = one(raw.from);
  const to = one(raw.to);
  const custom = isRealDay(from) && isRealDay(to) && from <= to;
  const limit = Number(one(raw.limit));
  const min = Number(one(raw.min));
  return {
    side: pick(one(raw.side), SIDES, 'mentors'),
    range: pick(one(raw.range), RANGES, '30'),
    ...(custom ? { from, to } : {}),
    limit: (LIMITS as readonly number[]).includes(limit)
      ? (limit as (typeof LIMITS)[number])
      : 30,
    kind: pick(one(raw.kind), KINDS, 'both'),
    outcome: pick(one(raw.outcome), OUTCOMES, 'all'),
    sort: pick(one(raw.sort), SORTS, 'total'),
    q: one(raw.q)?.trim().slice(0, 80) || undefined,
    accountType: pick(one(raw.accountType), ACCOUNT_TYPES, 'all'),
    minRequests: Number.isInteger(min) && min >= 2 && min <= 100 ? min : undefined,
    hasNumber: one(raw.hasNumber) === '1',
    includeExcluded: one(raw.includeExcluded) === '1',
  };
}

/** The query string for the backend. */
export function backendQuery(p: InsightsParams): string {
  const s = new URLSearchParams();
  if (p.from && p.to) {
    s.set('from', p.from);
    s.set('to', p.to);
  } else if (p.range === 'all') {
    s.set('all', 'true');
  } else {
    s.set('days', p.range);
  }
  s.set('limit', String(p.limit));
  s.set('kind', p.kind);
  s.set('outcome', p.outcome);
  s.set('sort', p.sort);
  if (p.q) s.set('q', p.q);
  if (p.side === 'aspirants' && p.accountType !== 'all') s.set('accountType', p.accountType);
  if (p.minRequests) s.set('minRequests', String(p.minRequests));
  if (p.hasNumber) s.set('hasNumber', 'true');
  if (p.includeExcluded) s.set('includeExcluded', 'true');
  return s.toString();
}

/** The page's own filters as a query string (for links such as Export). */
export function pageQuery(p: InsightsParams): string {
  const s = new URLSearchParams();
  s.set('side', p.side);
  if (p.from && p.to) {
    s.set('from', p.from);
    s.set('to', p.to);
  } else {
    s.set('range', p.range);
  }
  s.set('limit', String(p.limit));
  s.set('kind', p.kind);
  s.set('outcome', p.outcome);
  s.set('sort', p.sort);
  if (p.q) s.set('q', p.q);
  if (p.accountType !== 'all') s.set('accountType', p.accountType);
  if (p.minRequests) s.set('min', String(p.minRequests));
  if (p.hasNumber) s.set('hasNumber', '1');
  if (p.includeExcluded) s.set('includeExcluded', '1');
  return s.toString();
}
