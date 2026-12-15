'use client';

import { useState, useTransition } from 'react';
import { Button } from '../../../components/ui';
import { toast } from '../../../lib/toast';
import { unbanFromCommunity } from './actions';
import { formatWhen, type CommunityBanData } from './types';

export function BannedList({ bans }: { bans: CommunityBanData[] }) {
  const [gone, setGone] = useState<Set<string>>(new Set());
  const [pending, start] = useTransition();

  const unban = (b: CommunityBanData) =>
    start(async () => {
      try {
        await unbanFromCommunity(b.user.id);
        setGone((s) => new Set(s).add(b.user.id));
        toast.success(`${b.user.displayName} can post again.`);
      } catch (e) {
        toast.error(e instanceof Error ? e.message : 'Could not unblock');
      }
    });

  return (
    <ul className="divide-y divide-zinc-100 rounded-xl border border-zinc-200 bg-white dark:divide-zinc-800 dark:border-zinc-800 dark:bg-zinc-900">
      {bans
        .filter((b) => !gone.has(b.user.id))
        .map((b) => (
          <li key={b.user.id} className="flex items-center gap-3 p-4 text-sm">
            <div className="min-w-0 flex-1">
              <p className="font-medium text-zinc-900 dark:text-zinc-100">
                {b.user.displayName}
                {b.user.uniqueId ? ` (${b.user.uniqueId})` : ''}
              </p>
              <p className="text-xs text-zinc-500">
                {b.user.role.toLowerCase()} · blocked {formatWhen(b.createdAt)}
                {b.reason ? ` · ${b.reason}` : ''}
              </p>
            </div>
            <Button size="sm" disabled={pending} onClick={() => unban(b)}>
              Unblock
            </Button>
          </li>
        ))}
    </ul>
  );
}
