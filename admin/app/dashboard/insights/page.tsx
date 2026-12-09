import Link from 'next/link';
import { getAdminEmail } from '../../../lib/adminAuth';
import { backendFetch } from '../../../lib/backend';
import { FilterTabs, Input, Select, Table } from '../../../components/ui';
import { DashboardShell } from '../DashboardShell';
import {
  ACCOUNT_LABEL,
  ACCOUNT_TYPES,
  KIND_LABEL,
  KINDS,
  LIMITS,
  OUTCOMES,
  OUTCOME_LABEL,
  RANGES,
  RANGE_LABEL,
  SORTS,
  SORT_LABEL,
  backendQuery,
  pageQuery,
  parseParams,
  type InsightsParams,
  type Side,
} from './params';

interface InsightRow {
  rank: number;
  userId: string;
  uniqueId: string | null;
  name: string;
  accountType: string;
  total: number;
  chats: number;
  calls: number;
  connected: number;
  people: number;
  lastAt: string;
  phone: string | null;
  phoneSource: 'app' | 'website' | null;
}
interface InsightList {
  data: InsightRow[];
  matches: number;
  range: { from: string; to: string } | null;
  all: boolean;
}

const LINK_BTN =
  'inline-flex h-9 items-center rounded-md border border-zinc-300 bg-white px-3 text-sm font-medium text-zinc-700 hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300 dark:hover:bg-zinc-800';
const SUBMIT_BTN =
  'inline-flex h-9 items-center rounded-md bg-zinc-900 px-4 text-sm font-medium text-white hover:bg-zinc-800 dark:bg-zinc-100 dark:text-zinc-900 dark:hover:bg-zinc-200';
const CAPTION = 'text-xs font-medium uppercase tracking-wide text-zinc-500 dark:text-zinc-400';

const nf = (n: number) => n.toLocaleString('en-IN');
const day = (iso: string) =>
  new Date(iso).toLocaleDateString('en-IN', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    timeZone: 'UTC',
  });

function Field({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <label className="flex flex-col gap-1">
      <span className={CAPTION}>{label}</span>
      {children}
    </label>
  );
}

function Options({
  items,
  labels,
}: {
  items: readonly string[];
  labels: Record<string, string>;
}) {
  return (
    <>
      {items.map((i) => (
        <option key={i} value={i}>
          {labels[i]}
        </option>
      ))}
    </>
  );
}

function Filters({ p }: { p: InsightsParams }) {
  const aspirants = p.side === 'aspirants';
  return (
    <form
      method="get"
      className="mb-5 grid grid-cols-2 gap-3 rounded-xl border border-zinc-200/80 bg-white p-4 dark:border-zinc-800 dark:bg-zinc-900 md:grid-cols-4"
    >
      <input type="hidden" name="side" value={p.side} />
      <Field label="Show top">
        <Select name="limit" defaultValue={p.limit}>
          {LIMITS.map((l) => (
            <option key={l} value={l}>
              Top {l}
            </option>
          ))}
        </Select>
      </Field>
      <Field label="Period">
        <Select name="range" defaultValue={p.range}>
          <Options items={RANGES} labels={RANGE_LABEL} />
        </Select>
      </Field>
      <Field label="Count">
        <Select name="kind" defaultValue={p.kind}>
          <Options items={KINDS} labels={KIND_LABEL} />
        </Select>
      </Field>
      <Field label="Requests">
        <Select name="outcome" defaultValue={p.outcome}>
          <Options items={OUTCOMES} labels={OUTCOME_LABEL} />
        </Select>
      </Field>
      <Field label="Sort by">
        <Select name="sort" defaultValue={p.sort}>
          <Options items={SORTS} labels={SORT_LABEL} />
        </Select>
      </Field>
      {aspirants && (
        <Field label="Started by">
          <Select name="accountType" defaultValue={p.accountType}>
            <Options items={ACCOUNT_TYPES} labels={ACCOUNT_LABEL} />
          </Select>
        </Field>
      )}
      <Field label="At least this many requests">
        <Input
          name="min"
          type="number"
          min={2}
          max={100}
          defaultValue={p.minRequests}
          placeholder="Any"
        />
      </Field>
      <Field label="Name or unique ID">
        <Input name="q" defaultValue={p.q} maxLength={80} placeholder="Search" />
      </Field>
      <Field label="Custom range: from">
        <Input name="from" type="date" defaultValue={p.from} />
      </Field>
      <Field label="Custom range: to">
        <Input name="to" type="date" defaultValue={p.to} />
      </Field>
      <div className="col-span-2 flex flex-col justify-end gap-2 text-sm text-zinc-700 dark:text-zinc-300">
        <label className="flex items-center gap-2">
          <input type="checkbox" name="hasNumber" value="1" defaultChecked={p.hasNumber} />
          Only people with a mobile number
        </label>
        <label className="flex items-center gap-2">
          <input
            type="checkbox"
            name="includeExcluded"
            value="1"
            defaultChecked={p.includeExcluded}
          />
          Include deleted, admin and test accounts
        </label>
      </div>
      <p className="col-span-2 text-xs text-zinc-500 dark:text-zinc-400 md:col-span-4">
        A custom range (both days) replaces the Period choice.
      </p>
      <div className="col-span-2 flex items-end gap-2 md:col-span-4">
        <button type="submit" className={SUBMIT_BTN}>
          Apply filters
        </button>
        <Link href={`/dashboard/insights?side=${p.side}`} className={LINK_BTN}>
          Reset
        </Link>
      </div>
    </form>
  );
}

export default async function InsightsPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const p = parseParams(await searchParams);
  const email = await getAdminEmail();
  const list = await backendFetch<InsightList>(
    `/admin/insights/${p.side}?${backendQuery(p)}`,
  ).catch(() => null);
  const mentors = p.side === 'mentors';
  const tabHref = (s: Side) => `/dashboard/insights?${pageQuery({ ...p, side: s })}`;
  const period = list?.range
    ? `${list.range.from} to ${list.range.to}`
    : RANGE_LABEL[p.range].toLowerCase();

  return (
    <DashboardShell title="Insights" email={email}>
      <div className="mb-5">
        <FilterTabs
          items={['mentors', 'aspirants'] as const}
          current={p.side}
          hrefFor={tabHref}
          labelFor={(s) =>
            s === 'mentors' ? 'Most contacted mentors' : 'Who starts chats and calls'
          }
        />
      </div>

      <Filters p={p} />

      {!list ? (
        <p className="text-sm text-zinc-500 dark:text-zinc-400">
          The list is unavailable right now — the backend didn&apos;t respond.
        </p>
      ) : (
        <>
          <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
            <p className="text-sm text-zinc-600 dark:text-zinc-400">
              Showing {nf(list.data.length)} of {nf(list.matches)}{' '}
              {mentors ? 'mentors' : 'people'} · {period}. Numbers are the mobile numbers
              we hold (app login or website form); some people have none.
            </p>
            <a href={`/dashboard/insights/export?${pageQuery(p)}`} className={LINK_BTN}>
              Download CSV
            </a>
          </div>

          {list.data.length === 0 ? (
            <p className="rounded-xl border border-dashed border-zinc-300 px-4 py-8 text-center text-sm text-zinc-500 dark:border-zinc-700 dark:text-zinc-400">
              Nobody matches these filters.
            </p>
          ) : (
            <Table
              head={
                <tr>
                  <Table.HeadCell>#</Table.HeadCell>
                  <Table.HeadCell>Name</Table.HeadCell>
                  <Table.HeadCell>Mobile number</Table.HeadCell>
                  <Table.HeadCell>{mentors ? 'Received' : 'Started'}</Table.HeadCell>
                  <Table.HeadCell>Chats</Table.HeadCell>
                  <Table.HeadCell>Calls</Table.HeadCell>
                  <Table.HeadCell>Went ahead</Table.HeadCell>
                  <Table.HeadCell>
                    {mentors ? 'Different aspirants' : 'Different mentors'}
                  </Table.HeadCell>
                  <Table.HeadCell>Last request</Table.HeadCell>
                </tr>
              }
            >
              {list.data.map((r) => (
                <Table.Row key={r.userId}>
                  <Table.Cell>{r.rank}</Table.Cell>
                  <Table.Cell>
                    <Link
                      href={`/dashboard/users/${r.userId}`}
                      className="font-medium text-zinc-900 hover:underline dark:text-zinc-100"
                    >
                      {r.name}
                    </Link>
                    <div className="text-xs text-zinc-500 dark:text-zinc-400">
                      {r.accountType}
                      {r.uniqueId ? ` · ${r.uniqueId}` : ''}
                    </div>
                  </Table.Cell>
                  <Table.Cell>
                    {r.phone ? (
                      <>
                        {r.phone}
                        <div className="text-xs text-zinc-500 dark:text-zinc-400">
                          {r.phoneSource === 'website' ? 'Website sign-up' : 'App login'}
                        </div>
                      </>
                    ) : (
                      <span className="text-zinc-400">Not stored</span>
                    )}
                  </Table.Cell>
                  <Table.Cell className="font-semibold">{nf(r.total)}</Table.Cell>
                  <Table.Cell>{nf(r.chats)}</Table.Cell>
                  <Table.Cell>{nf(r.calls)}</Table.Cell>
                  <Table.Cell>{nf(r.connected)}</Table.Cell>
                  <Table.Cell>{nf(r.people)}</Table.Cell>
                  <Table.Cell>{day(r.lastAt)}</Table.Cell>
                </Table.Row>
              ))}
            </Table>
          )}
        </>
      )}
    </DashboardShell>
  );
}
