import { backendFetch } from '../../../lib/backend';
import { getAdminEmail } from '../../../lib/adminAuth';
import { EmptyState, FilterTabs } from '../../../components/ui';
import { DashboardShell } from '../DashboardShell';
import { BannedList } from './BannedList';
import { PostCard } from './PostCard';
import { ReportCard } from './ReportCard';
import { WordsPanel } from './WordsPanel';
import type {
  CommunityBanData,
  CommunityPostData,
  CommunityReportData,
  CommunityWordList,
} from './types';

const TABS = ['reports', 'posts', 'words', 'blocked'] as const;
type Tab = (typeof TABS)[number];
const TAB_LABELS: Record<Tab, string> = {
  reports: 'Reports',
  posts: 'All posts',
  words: 'Flagged words',
  blocked: 'Blocked from posting',
};

const REPORT_STATUSES = ['OPEN', 'RESOLVED', 'DISMISSED', 'ALL'] as const;
const POST_STATUSES = ['ALL', 'REPORTED', 'VISIBLE', 'HIDDEN', 'DELETED'] as const;

const label = (s: string) => s.charAt(0) + s.slice(1).toLowerCase();

export default async function CommunityPage({
  searchParams,
}: {
  searchParams: Promise<{ tab?: string; status?: string }>;
}) {
  const { tab: rawTab, status: rawStatus } = await searchParams;
  const tab: Tab = TABS.includes(rawTab as Tab) ? (rawTab as Tab) : 'reports';
  const email = await getAdminEmail();

  let body: React.ReactNode;
  if (tab === 'reports') {
    const status = REPORT_STATUSES.includes(rawStatus as (typeof REPORT_STATUSES)[number])
      ? rawStatus!
      : 'OPEN';
    const qs = status === 'ALL' ? '' : `?status=${status}`;
    const { data } = await backendFetch<{ data: CommunityReportData[] }>(
      `/admin/community/reports${qs}`,
    ).catch(() => ({ data: [] as CommunityReportData[] }));
    body = (
      <>
        <FilterTabs
          size="sm"
          items={REPORT_STATUSES}
          current={status as (typeof REPORT_STATUSES)[number]}
          hrefFor={(s) => `/dashboard/community?tab=reports&status=${s}`}
          labelFor={label}
        />
        <div className="mt-4 space-y-3">
          {data.length === 0 ? (
            <EmptyState icon="flag">
              {status === 'OPEN' ? 'No open reports. The community is behaving.' : 'Nothing here.'}
            </EmptyState>
          ) : (
            data.map((r) => <ReportCard key={r.id} report={r} />)
          )}
        </div>
      </>
    );
  } else if (tab === 'posts') {
    const status = POST_STATUSES.includes(rawStatus as (typeof POST_STATUSES)[number])
      ? rawStatus!
      : 'ALL';
    const qs = status === 'ALL' ? '' : `?status=${status}`;
    const { data } = await backendFetch<{ data: CommunityPostData[] }>(
      `/admin/community/posts${qs}`,
    ).catch(() => ({ data: [] as CommunityPostData[] }));
    body = (
      <>
        <FilterTabs
          size="sm"
          items={POST_STATUSES}
          current={status as (typeof POST_STATUSES)[number]}
          hrefFor={(s) => `/dashboard/community?tab=posts&status=${s}`}
          labelFor={label}
        />
        <div className="mt-4 space-y-3">
          {data.length === 0 ? (
            <EmptyState icon="message">No posts here yet.</EmptyState>
          ) : (
            data.map((p) => <PostCard key={p.id} post={p} />)
          )}
        </div>
        {data.length >= 50 && (
          <p className="mt-3 text-xs text-zinc-500">Showing the latest 50.</p>
        )}
      </>
    );
  } else if (tab === 'words') {
    const list = await backendFetch<CommunityWordList>('/admin/community/words').catch(
      () => ({ builtIn: [], added: [], allowed: [] }) as CommunityWordList,
    );
    body = <WordsPanel initial={list} />;
  } else {
    const { data } = await backendFetch<{ data: CommunityBanData[] }>(
      '/admin/community/bans',
    ).catch(() => ({ data: [] as CommunityBanData[] }));
    body =
      data.length === 0 ? (
        <EmptyState icon="ban">Nobody is blocked from posting.</EmptyState>
      ) : (
        <BannedList bans={data} />
      );
  }

  return (
    <DashboardShell title="Community" email={email}>
      <p className="mb-5 text-sm text-zinc-500 dark:text-zinc-400">
        Posts and comments from the app&apos;s Home feed. Phone numbers, links, emails
        and handles are blocked automatically before anything is posted. Abusive words
        are not blocked: the app shows a strict warning that foul language leads to
        permanent account restriction, and the person can still post, so act on them
        through Reports and Blocked from posting. A post or comment reported by 3
        different people is hidden until you review it. This is also where the flagged
        words are edited.
      </p>
      <FilterTabs
        items={TABS}
        current={tab}
        hrefFor={(t) => `/dashboard/community?tab=${t}`}
        labelFor={(t) => TAB_LABELS[t]}
      />
      <div className="mt-5">{body}</div>
    </DashboardShell>
  );
}
