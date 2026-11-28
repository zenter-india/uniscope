import { request } from "./api";
import { PLAY_STORE_URL } from "./app-links";

/** UNI-43 — a referral code is the inviter's Uniscope ID: A/M + 11 digits. */
export const REFERRAL_CODE_PATTERN = /^[AM]\d{11}$/;

export function normalizeReferralCode(raw: string): string {
  return decodeURIComponent(raw).replace(/\s/g, "").toUpperCase();
}

export interface InviteInfo {
  code: string;
  referrerName: string;
  referrerRole: "ASPIRANT" | "MENTOR";
}

/** Public, unauthenticated: who owns this code (alias + role only). */
export function fetchInvite(code: string): Promise<InviteInfo> {
  return request<InviteInfo>(`/referrals/lookup/${encodeURIComponent(code)}`);
}

/** Play Store link carrying the code, so the Android app can read it after
 * install (Google Play Install Referrer) and fill it in automatically. */
export function playStoreUrlWithCode(code: string): string {
  if (!PLAY_STORE_URL) return "";
  const sep = PLAY_STORE_URL.includes("?") ? "&" : "?";
  return `${PLAY_STORE_URL}${sep}referrer=${encodeURIComponent(`uniscope_ref=${code}`)}`;
}

/** Server-side lookup for link previews (page title + preview image).
 * Cached for an hour so a link shared in a busy group doesn't hit the
 * backend once per preview; returns null when the code is unknown. */
export async function fetchInviteForPreview(code: string): Promise<InviteInfo | null> {
  if (!REFERRAL_CODE_PATTERN.test(code)) return null;
  const base =
    process.env.NEXT_PUBLIC_API_URL ?? "https://uniscope-production.up.railway.app/api/v1";
  try {
    const res = await fetch(`${base}/referrals/lookup/${encodeURIComponent(code)}`, {
      next: { revalidate: 3600 },
    });
    return res.ok ? ((await res.json()) as InviteInfo) : null;
  } catch {
    return null;
  }
}

/** Public site address used in link previews (absolute URLs required). */
export const SITE_URL = process.env.NEXT_PUBLIC_SITE_URL ?? "https://uniscope.in";

/** Funnel counter (UNI-43): one VIEW per page load, one STORE_CLICK when the
 * visitor heads to a store. Stores only the code, the kind and the phone type.
 * keepalive lets the request finish even if the page is navigating away. */
export function trackInvite(code: string, kind: "VIEW" | "STORE_CLICK", platform: string): void {
  if (!REFERRAL_CODE_PATTERN.test(code)) return;
  const base =
    process.env.NEXT_PUBLIC_API_URL ?? "https://uniscope-production.up.railway.app/api/v1";
  fetch(`${base}/referrals/track`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ code, kind, platform }),
    keepalive: true,
  }).catch(() => {
    /* counting must never get in the visitor's way */
  });
}
