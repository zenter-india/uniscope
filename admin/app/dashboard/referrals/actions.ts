'use server';

import { revalidatePath } from 'next/cache';
import { backendFetch } from '../../../lib/backend';

type Result = { ok: true } | { ok: false; error: string };

/** Cancel a referral (fraud, duplicate account…). If its reward was already
 * paid, the backend takes it back from the referrer's wallet (and the invited mentor's ₹50 welcome bonus) and tells them.
 * Returns the failure reason instead of throwing so the admin sees it. */
export async function cancelReferral(id: string, note: string): Promise<Result> {
  try {
    await backendFetch(`/admin/referrals/${encodeURIComponent(id)}/cancel`, {
      method: 'POST',
      body: JSON.stringify({ note }),
    });
    revalidatePath('/dashboard/referrals');
    revalidatePath(`/dashboard/referrals/${id}`);
    return { ok: true };
  } catch (e) {
    return { ok: false, error: e instanceof Error ? e.message : 'Could not cancel the referral' };
  }
}
