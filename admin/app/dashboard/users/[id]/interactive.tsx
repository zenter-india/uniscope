'use client';

import { useState, useTransition } from 'react';
import { Button } from '../../../../components/ui';
import { ConfirmButton } from '../../../../components/ConfirmButton';
import { toast } from '../../../../lib/toast';
import { getVerificationDocumentUrl, setUserBanned, updateUserProfile } from './actions';

export function BanToggle({
  userId,
  isBanned,
  disabled,
}: {
  userId: string;
  isBanned: boolean;
  disabled?: boolean;
}) {
  const [error, setError] = useState<string | null>(null);
  const [isPending, startTransition] = useTransition();

  const toggle = () => {
    setError(null);
    startTransition(async () => {
      try {
        await setUserBanned(userId, !isBanned);
        toast.success(isBanned ? 'User unbanned.' : 'User banned.');
      } catch (e) {
        const msg = e instanceof Error ? e.message : 'Could not update user';
        setError(msg);
        toast.error(msg);
      }
    });
  };

  return (
    <div className="flex flex-col items-end gap-1">
      {isBanned ? (
        <Button onClick={toggle} disabled={isPending || disabled} size="sm" variant="secondary">
          Unban user
        </Button>
      ) : (
        <ConfirmButton variant="dangerSolid" onConfirm={toggle} disabled={isPending || disabled}>
          Ban user
        </ConfirmButton>
      )}
      {error && <p className="text-xs text-red-600 dark:text-red-400">{error}</p>}
    </div>
  );
}

/** Marks (or unmarks) the account as the official Uniscope account. It uses the
 * app like a user but has no Sessions or Wallet, and cannot call or chat. */
export function OfficialToggle({
  userId,
  isOfficial,
}: {
  userId: string;
  isOfficial: boolean;
}) {
  const [error, setError] = useState<string | null>(null);
  const [isPending, startTransition] = useTransition();

  const toggle = () => {
    setError(null);
    startTransition(async () => {
      const res = await updateUserProfile(userId, { isOfficial: !isOfficial });
      if (res.ok) {
        toast.success(
          isOfficial
            ? 'No longer the official Uniscope account.'
            : 'Marked as the official Uniscope account.',
        );
      } else {
        setError(res.error);
        toast.error(res.error);
      }
    });
  };

  return (
    <div className="flex flex-col items-end gap-1">
      <ConfirmButton variant="secondary" onConfirm={toggle} disabled={isPending}>
        {isOfficial ? 'Remove official status' : 'Make official Uniscope account'}
      </ConfirmButton>
      {error && <p className="text-xs text-red-600 dark:text-red-400">{error}</p>}
    </div>
  );
}

export function VerificationDocButton({ requestId }: { requestId: string }) {
  const [url, setUrl] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [isPending, startTransition] = useTransition();

  const view = () => {
    setError(null);
    startTransition(async () => {
      try {
        setUrl(await getVerificationDocumentUrl(requestId));
      } catch (e) {
        setError(e instanceof Error ? e.message : 'Could not load document');
      }
    });
  };

  return (
    <div>
      <Button onClick={view} disabled={isPending} size="sm">
        View document
      </Button>
      {error && <p className="mt-1 text-xs text-red-600 dark:text-red-400">{error}</p>}
      {url && (
        <a
          href={url}
          target="_blank"
          rel="noreferrer"
          className="mt-2 block overflow-hidden rounded-lg border border-zinc-200 dark:border-zinc-800"
        >
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img
            src={url}
            alt="Verification document"
            className="max-h-72 w-full object-contain"
          />
        </a>
      )}
    </div>
  );
}
