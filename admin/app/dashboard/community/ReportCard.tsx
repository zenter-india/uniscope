'use client';

import { useState, useTransition } from 'react';
import { Badge, Button, Textarea } from '../../../components/ui';
import { toast } from '../../../lib/toast';
import { banFromCommunity, resolveCommunityReport, unbanFromCommunity } from './actions';
import { formatWhen, plainText, REASON_LABELS, type CommunityReportData } from './types';

export function ReportCard({ report }: { report: CommunityReportData }) {
  const [note, setNote] = useState('');
  const [pending, start] = useTransition();
  const [done, setDone] = useState(false);
  const open = report.status === 'OPEN';
  const author = report.target?.author;

  const run = (fn: () => Promise<void>, ok: string, closes = true) =>
    start(async () => {
      try {
        await fn();
        toast.success(ok);
        if (closes) setDone(true);
      } catch (e) {
        toast.error(e instanceof Error ? e.message : 'Something went wrong');
      }
    });

  if (done) return null;

  return (
    <div className="rounded-xl border border-zinc-200 bg-white p-4 dark:border-zinc-800 dark:bg-zinc-900">
      <div className="flex flex-wrap items-center gap-2">
        <Badge tone="danger">{REASON_LABELS[report.reason] ?? report.reason}</Badge>
        <Badge>{report.kind === 'COMMENT' ? 'Comment' : 'Post'}</Badge>
        {report.status !== 'OPEN' && <Badge tone="success">{report.status}</Badge>}
        {report.target && report.target.status !== 'VISIBLE' && (
          <Badge tone="warning">
            {report.target.autoHidden
              ? 'Auto-hidden after 10 reports'
              : `Content ${report.target.status.toLowerCase()}`}
          </Badge>
        )}
        <span className="ml-auto text-xs text-zinc-500">{formatWhen(report.createdAt)}</span>
      </div>

      {report.target ? (
        <blockquote className="mt-3 whitespace-pre-wrap rounded-lg bg-zinc-50 p-3 text-sm text-zinc-800 dark:bg-zinc-800/60 dark:text-zinc-200">
          {plainText(report.target.text)}
          {!!report.target.options?.length && (
            <ul className="mt-2 list-disc pl-5 text-zinc-600 dark:text-zinc-400">
              {report.target.options.map((o) => (
                <li key={o}>{o}</li>
              ))}
            </ul>
          )}
        </blockquote>
      ) : (
        <p className="mt-3 text-sm text-zinc-500">The reported content no longer exists.</p>
      )}

      <dl className="mt-3 grid gap-1 text-xs text-zinc-600 dark:text-zinc-400 sm:grid-cols-2">
        {author && (
          <div>
            <dt className="inline font-medium">Written by: </dt>
            <dd className="inline">
              {author.displayName}
              {author.uniqueId ? ` (${author.uniqueId})` : ''} · {author.role.toLowerCase()}
              {author.banned && <span className="ml-1 text-red-600">· blocked from posting</span>}
            </dd>
          </div>
        )}
        <div>
          <dt className="inline font-medium">Reported by: </dt>
          <dd className="inline">
            {report.reporter.displayName}
            {report.reporter.uniqueId ? ` (${report.reporter.uniqueId})` : ''}
          </dd>
        </div>
        {report.details && (
          <div className="sm:col-span-2">
            <dt className="inline font-medium">Their note: </dt>
            <dd className="inline">{report.details}</dd>
          </div>
        )}
        {report.adminNote && (
          <div className="sm:col-span-2">
            <dt className="inline font-medium">Admin note: </dt>
            <dd className="inline">{report.adminNote}</dd>
          </div>
        )}
      </dl>

      {open && (
        <>
          <Textarea
            className="mt-3"
            rows={2}
            placeholder="Optional note for the record"
            value={note}
            onChange={(e) => setNote(e.target.value)}
          />
          <div className="mt-3 flex flex-wrap gap-2">
            {report.target?.status === 'VISIBLE' && (
              <Button
                variant="dangerSolid"
                disabled={pending}
                onClick={() =>
                  run(
                    () =>
                      resolveCommunityReport(report.id, 'RESOLVED', {
                        adminNote: note || undefined,
                        hideContent: true,
                      }),
                    `${report.kind === 'COMMENT' ? 'Comment' : 'Post'} hidden and report resolved.`,
                  )
                }
              >
                {`Hide ${report.kind === 'COMMENT' ? 'comment' : 'post'} & resolve`}
              </Button>
            )}
            <Button
              disabled={pending}
              onClick={() =>
                run(
                  () => resolveCommunityReport(report.id, 'RESOLVED', { adminNote: note || undefined }),
                  'Report resolved.',
                )
              }
            >
              Resolve, keep visible
            </Button>
            <Button
              variant="ghost"
              disabled={pending}
              onClick={() =>
                run(
                  () => resolveCommunityReport(report.id, 'DISMISSED', { adminNote: note || undefined }),
                  'Report dismissed.',
                )
              }
            >
              Dismiss
            </Button>
            {author &&
              (author.banned ? (
                <Button
                  variant="ghost"
                  disabled={pending}
                  onClick={() => run(() => unbanFromCommunity(author.id), 'Author can post again.', false)}
                >
                  Unblock author
                </Button>
              ) : (
                <Button
                  variant="danger"
                  disabled={pending}
                  onClick={() => {
                    if (!confirm(`Block ${author.displayName} from posting and commenting?`)) return;
                    run(
                      () => banFromCommunity(author.id, note || REASON_LABELS[report.reason]),
                      'Author blocked from posting.',
                      false,
                    );
                  }}
                >
                  Block author from posting
                </Button>
              ))}
          </div>
        </>
      )}
    </div>
  );
}
