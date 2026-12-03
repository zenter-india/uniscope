'use client';

import { useState, useTransition } from 'react';
import { Button, Card, Textarea } from '../../../components/ui';
import { cancelReferral } from './actions';

/** Admin "Cancel referral" box on the detail page. Needs a reason; asks for
 * confirmation, and spells out that a paid reward will be taken back. */
export function CancelReferral({
  id,
  paidLabel,
}: {
  id: string;
  /** e.g. "₹50" when the reward was already paid, else null. */
  paidLabel: string | null;
}) {
  const [open, setOpen] = useState(false);
  const [note, setNote] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [isPending, startTransition] = useTransition();

  if (!open) {
    return (
      <Button variant="secondary" onClick={() => setOpen(true)}>
        Cancel referral…
      </Button>
    );
  }

  const submit = () => {
    if (note.trim().length < 3) {
      setError('Add a short reason, e.g. "Same person, second phone".');
      return;
    }
    const warning = paidLabel
      ? `Cancel this referral and take ${paidLabel} back from the referrer's wallet, and the ₹50 welcome bonus back from the invited mentor's wallet (if they got it)? Both will be notified.`
      : 'Cancel this referral? It will never be paid.';
    if (!window.confirm(warning)) return;
    setError(null);
    startTransition(async () => {
      const res = await cancelReferral(id, note.trim());
      if (!res.ok) setError(res.error);
    });
  };

  return (
    <Card className="space-y-3 border-red-200 p-4 dark:border-red-500/30">
      <p className="text-sm font-medium text-zinc-900 dark:text-zinc-100">Cancel referral</p>
      <p className="text-xs text-zinc-500 dark:text-zinc-400">
        {paidLabel
          ? `The ${paidLabel} already paid will be taken back from the referrer's wallet, and the ₹50 welcome bonus from the invited mentor's wallet (if they got it). Both will be told.`
          : 'It will be marked cancelled and never paid.'}
      </p>
      <Textarea
        rows={2}
        maxLength={500}
        value={note}
        onChange={(e) => {
          setNote(e.target.value);
          if (error) setError(null);
        }}
        placeholder="Reason (kept with the referral)"
        aria-label="Reason for cancelling"
      />
      {error && <p className="text-sm text-red-600 dark:text-red-400">{error}</p>}
      <div className="flex gap-2">
        <Button variant="danger" onClick={submit} disabled={isPending}>
          {isPending ? 'Cancelling…' : 'Cancel referral'}
        </Button>
        <Button variant="ghost" onClick={() => setOpen(false)} disabled={isPending}>
          Keep it
        </Button>
      </div>
    </Card>
  );
}
