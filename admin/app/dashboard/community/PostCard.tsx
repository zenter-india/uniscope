'use client';

import { useState, useTransition } from 'react';
import { Badge, Button } from '../../../components/ui';
import { toast } from '../../../lib/toast';
import {
  banFromCommunity,
  loadPostComments,
  setCommentStatus,
  setPostStatus,
  unbanFromCommunity,
} from './actions';
import {
  formatWhen,
  plainText,
  type CommunityCommentData,
  type CommunityPostData,
} from './types';

const STATUS_TONE = { VISIBLE: 'success', HIDDEN: 'warning', DELETED: 'neutral' } as const;

export function PostCard({ post }: { post: CommunityPostData }) {
  const [status, setStatus] = useState(post.status);
  const [banned, setBanned] = useState(!!post.author.banned);
  const [comments, setComments] = useState<CommunityCommentData[] | null>(null);
  const [pending, start] = useTransition();

  const run = (fn: () => Promise<void>, ok: string, after?: () => void) =>
    start(async () => {
      try {
        await fn();
        after?.();
        toast.success(ok);
      } catch (e) {
        toast.error(e instanceof Error ? e.message : 'Something went wrong');
      }
    });

  const toggleComments = () => {
    if (comments) return setComments(null);
    start(async () => {
      try {
        setComments(await loadPostComments(post.id));
      } catch (e) {
        toast.error(e instanceof Error ? e.message : 'Could not load comments');
      }
    });
  };

  const setComment = (c: CommunityCommentData, next: 'VISIBLE' | 'HIDDEN') =>
    run(
      () => setCommentStatus(c.id, next),
      next === 'HIDDEN' ? 'Comment hidden.' : 'Comment visible again.',
      () =>
        setComments((list) =>
          list ? list.map((x) => (x.id === c.id ? { ...x, status: next } : x)) : list,
        ),
    );

  return (
    <div className="rounded-xl border border-zinc-200 bg-white p-4 dark:border-zinc-800 dark:bg-zinc-900">
      <div className="flex flex-wrap items-center gap-2">
        <Badge tone="info">{post.type.charAt(0) + post.type.slice(1).toLowerCase()}</Badge>
        <Badge tone={STATUS_TONE[status]}>{status.toLowerCase()}</Badge>
        {post.autoHidden && status === 'HIDDEN' && <Badge tone="warning">auto-hidden after 10 reports</Badge>}
        {post.openReports > 0 && (
          <Badge tone="danger">
            {post.openReports} open report{post.openReports > 1 ? 's' : ''}
          </Badge>
        )}
        <span className="ml-auto text-xs text-zinc-500">
          {formatWhen(post.createdAt)}
          {post.editedAt ? ' · edited' : ''}
        </span>
      </div>

      <p className="mt-3 whitespace-pre-wrap text-sm text-zinc-800 dark:text-zinc-200">
        {plainText(post.text)}
      </p>

      {post.poll && (
        <div className="mt-2 rounded-lg bg-zinc-50 p-3 text-sm dark:bg-zinc-800/60">
          <ul className="space-y-1">
            {post.poll.options.map((o) => (
              <li key={o.text} className="flex justify-between gap-3 text-zinc-800 dark:text-zinc-200">
                <span>{o.text}</span>
                <span className="text-zinc-500">
                  {o.votes} vote{o.votes === 1 ? '' : 's'}
                </span>
              </li>
            ))}
          </ul>
          <p className="mt-2 text-xs text-zinc-500">
            {new Date(post.poll.endsAt) > new Date() ? 'Open until ' : 'Ended '}
            {formatWhen(post.poll.endsAt)}
          </p>
        </div>
      )}

      <p className="mt-2 text-xs text-zinc-500">
        {post.author.displayName}
        {post.author.uniqueId ? ` (${post.author.uniqueId})` : ''} · {post.author.role.toLowerCase()}
        {banned && <span className="text-red-600"> · blocked from posting</span>} ·{' '}
        {post.reactionCount} reactions · {post.commentCount} comments
      </p>

      <div className="mt-3 flex flex-wrap gap-2">
        {status === 'VISIBLE' && (
          <Button
            variant="danger"
            disabled={pending}
            onClick={() => run(() => setPostStatus(post.id, 'HIDDEN'), 'Post hidden.', () => setStatus('HIDDEN'))}
          >
            Hide post
          </Button>
        )}
        {status === 'HIDDEN' && (
          <Button
            disabled={pending}
            onClick={() =>
              run(() => setPostStatus(post.id, 'VISIBLE'), 'Post visible again.', () => setStatus('VISIBLE'))
            }
          >
            Show post again
          </Button>
        )}
        {post.commentCount > 0 && (
          <Button variant="ghost" disabled={pending} onClick={toggleComments}>
            {comments ? 'Hide comments' : `View comments (${post.commentCount})`}
          </Button>
        )}
        {banned ? (
          <Button
            variant="ghost"
            disabled={pending}
            onClick={() => run(() => unbanFromCommunity(post.author.id), 'Author can post again.', () => setBanned(false))}
          >
            Unblock author
          </Button>
        ) : (
          <Button
            variant="ghost"
            disabled={pending}
            onClick={() => {
              if (!confirm(`Block ${post.author.displayName} from posting and commenting?`)) return;
              run(() => banFromCommunity(post.author.id), 'Author blocked from posting.', () => setBanned(true));
            }}
          >
            Block author
          </Button>
        )}
      </div>

      {comments && (
        <ul className="mt-3 space-y-2 border-t border-zinc-100 pt-3 dark:border-zinc-800">
          {comments.map((c) => (
            <li key={c.id} className="flex items-start gap-3 text-sm">
              <div className="min-w-0 flex-1">
                <p className="whitespace-pre-wrap text-zinc-800 dark:text-zinc-200">
                  {c.parentId ? <span className="text-zinc-400">↳ reply · </span> : null}
                  {c.text}
                </p>
                <p className="mt-0.5 text-xs text-zinc-500">
                  {c.author.displayName} · {formatWhen(c.createdAt)} · {c.status.toLowerCase()}
                  {c.autoHidden && c.status === 'HIDDEN' ? ' (auto-hidden)' : ''}
                  {c.openReports > 0 && <span className="text-red-600"> · {c.openReports} open report(s)</span>}
                </p>
              </div>
              {c.status === 'VISIBLE' && (
                <Button size="sm" variant="danger" disabled={pending} onClick={() => setComment(c, 'HIDDEN')}>
                  Hide
                </Button>
              )}
              {c.status === 'HIDDEN' && (
                <Button size="sm" disabled={pending} onClick={() => setComment(c, 'VISIBLE')}>
                  Show
                </Button>
              )}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
