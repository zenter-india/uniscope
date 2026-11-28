"use client";

import { useEffect, useState, useSyncExternalStore } from "react";
import { Check, Copy, Gift, ShieldCheck, Smartphone } from "lucide-react";
import { StoreButton } from "./StoreButton";
import { NAVY_GLOW } from "./DownloadBand";
import { APP_STORE_URL, PLAY_STORE_URL } from "../lib/app-links";
import {
  fetchInvite,
  playStoreUrlWithCode,
  trackInvite,
  REFERRAL_CODE_PATTERN,
  type InviteInfo,
} from "../lib/referral";

type Device = "android" | "ios" | "other";

function detectDevice(): Device {
  const ua = navigator.userAgent;
  if (/android/i.test(ua)) return "android";
  // iPadOS reports itself as a Mac, but has touch.
  if (/iPhone|iPad|iPod/i.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)) {
    return "ios";
  }
  return "other";
}

const noopSubscribe = () => () => {};

async function copyText(text: string): Promise<boolean> {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    return false;
  }
}

/** The uniscope.in/r/CODE landing page: who invited you, your code, and the
 * right store for this phone. On Android the code travels through the Play
 * Store link; on iPhone it can't, so the code is shown big (and is also in
 * the shared message) for the user to type at sign-up. Phones are sent to
 * their store automatically after a short countdown; computers see both. */
export function InviteLanding({ code }: { code: string }) {
  const valid = REFERRAL_CODE_PATTERN.test(code);
  const [invite, setInvite] = useState<InviteInfo | null>(null);
  const [state, setState] = useState<"loading" | "ok" | "notfound">(valid ? "loading" : "notfound");
  // Read on the client only; the server render assumes "other" (show both).
  const detected = useSyncExternalStore(noopSubscribe, detectDevice, () => "other" as Device);
  const [showAll, setShowAll] = useState(false);
  const device: Device = showAll ? "other" : detected;
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    if (!valid) return;
    let cancelled = false;
    fetchInvite(code)
      .then((info) => {
        if (!cancelled) {
          setInvite(info);
          setState("ok");
          // Funnel: one visit per load of a valid invite.
          trackInvite(code, "VIEW", detectDevice());
        }
      })
      .catch(() => !cancelled && setState("notfound"));
    return () => {
      cancelled = true;
    };
  }, [code, valid]);

  const showCode = state === "ok";

  // Phones are sent to their store automatically. iPhone waits longer: the
  // App Store can't carry the code, so they need a moment to note it (it's
  // also in the message they were sent).
  const autoTarget =
    showCode && device === "android"
      ? playStoreUrlWithCode(code)
      : showCode && device === "ios"
        ? APP_STORE_URL
        : "";
  const redirectSeconds = device === "ios" ? 6 : 3;
  const [secondsLeft, setSecondsLeft] = useState<number | null>(null);
  useEffect(() => {
    if (!autoTarget) return;
    const started = Date.now();
    const tick = setInterval(() => {
      const left = redirectSeconds - Math.floor((Date.now() - started) / 1000);
      if (left <= 0) {
        clearInterval(tick);
        trackInvite(code, "STORE_CLICK", device);
        window.location.assign(autoTarget);
      } else {
        setSecondsLeft(left);
      }
    }, 250);
    return () => clearInterval(tick);
  }, [autoTarget, redirectSeconds, code, device]);
  const storeName = device === "ios" ? "the App Store" : "Google Play";
  const onCopy = async () => {
    if (await copyText(code)) {
      setCopied(true);
      setTimeout(() => setCopied(false), 2500);
    }
  };
  // Copy the code on the way to a store, so it's ready to paste in the app.
  const copyOnTheWay = () => {
    if (!showCode) return;
    void copyText(code);
    trackInvite(code, "STORE_CLICK", device);
  };

  // Only a valid invite carries the code through the Play Store.
  const androidHref = showCode ? playStoreUrlWithCode(code) : PLAY_STORE_URL;
  const stores = {
    android: (
      <div key="android" onClickCapture={copyOnTheWay}>
        <StoreButton store="android" href={androidHref} />
      </div>
    ),
    ios: (
      <div key="ios" onClickCapture={copyOnTheWay}>
        <StoreButton store="ios" href={APP_STORE_URL} />
      </div>
    ),
  };
  const order = device === "ios" ? ["ios", "android"] : ["android", "ios"];
  const visible = device === "other" ? order : order.slice(0, 1);

  return (
    <section className="relative overflow-hidden bg-navy-deep text-white" style={{ backgroundImage: NAVY_GLOW }}>
      <div className="mx-auto max-w-[640px] px-5 pb-16 pt-10 text-center sm:px-6 md:pb-20 md:pt-20">
        <span className="mx-auto flex h-14 w-14 items-center justify-center rounded-[18px] bg-gold-400/15 text-gold-400 sm:h-16 sm:w-16 sm:rounded-[20px]">
          <Gift size={28} aria-hidden="true" />
        </span>

        {state === "loading" && <p className="mt-6 text-[16px] text-white/70">Opening your invite…</p>}

        {state === "ok" && invite && (
          <>
            <h1 className="mt-5 text-[clamp(26px,7vw,44px)] font-extrabold leading-[1.15]">
              {/* Name on its own line so it never breaks mid-name on phones. */}
              <span className="block break-words text-gold-400">{invite.referrerName}</span>
              <span className="block">invited you to Uniscope</span>
            </h1>
            <p className="mx-auto mt-3 max-w-[480px] text-[15px] leading-relaxed text-white/75 sm:mt-4 sm:text-[16px]">
              Join as a PG mentor and guide students about your college. Invites are for PG mentors.
            </p>

            <div className="mx-auto mt-7 w-full max-w-[360px] rounded-[18px] border border-white/15 bg-white/10 px-4 py-4 sm:mt-8">
              <p className="text-[12.5px] font-bold uppercase tracking-wide text-sky-300">Your invite code</p>
              {/* Stacked on phones (code above the button); side by side from sm up. */}
              <div className="mt-2 flex flex-col items-center justify-center gap-2.5 sm:flex-row sm:gap-3">
                <span className="font-mono text-[22px] font-extrabold tracking-[0.1em] sm:text-[24px] sm:tracking-[0.12em]">
                  {code}
                </span>
                <button
                  type="button"
                  onClick={onCopy}
                  aria-label="Copy invite code"
                  className="inline-flex min-h-[40px] items-center justify-center gap-1.5 rounded-[10px] bg-white px-4 py-2 text-[14px] font-extrabold text-navy-deep transition hover:bg-[#f1f4ff]"
                >
                  {copied ? <Check size={15} aria-hidden="true" /> : <Copy size={15} aria-hidden="true" />}
                  {copied ? "Copied" : "Copy"}
                </button>
              </div>
              <p className="mx-auto mt-3 max-w-[280px] text-[13px] leading-snug text-white/65">
                {device === "android"
                  ? "It's filled in for you when you install from Google Play."
                  : "Enter it when the app asks “Were you invited by someone?”"}
              </p>
            </div>
            {autoTarget && (
              <p className="mt-6 text-[15px] font-semibold text-white/85" aria-live="polite">
                Taking you to {storeName}
                {secondsLeft !== null ? ` in ${secondsLeft}…` : "…"}
              </p>
            )}
          </>
        )}

        {state === "notfound" && (
          <>
            <h1 className="mt-6 text-[clamp(26px,5.4vw,40px)] font-extrabold leading-[1.1] text-balance">
              This invite link isn&rsquo;t valid
            </h1>
            <p className="mx-auto mt-4 max-w-[460px] text-[16px] leading-relaxed text-white/75">
              Check the link with the person who sent it. You can still download Uniscope below.
            </p>
          </>
        )}

        <div className="mt-7 flex flex-col items-center justify-center gap-3 sm:mt-9 sm:flex-row sm:flex-wrap">
          {visible.map((k) => stores[k as keyof typeof stores])}
        </div>
        {device !== "other" && (
          <button
            type="button"
            onClick={() => setShowAll(true)}
            className="mt-4 text-[13.5px] font-semibold text-white/70 underline underline-offset-4 hover:text-white"
          >
            {autoTarget ? "Stay on this page" : "Using a different phone?"}
          </button>
        )}

        <ul className="mt-9 flex flex-col items-center gap-2.5 sm:mt-10 sm:flex-row sm:flex-wrap sm:justify-center sm:gap-x-6">
          <li className="flex items-center gap-2 text-[13px] font-semibold text-white/80">
            <Smartphone size={16} aria-hidden="true" className="text-sky-300" />
            Sign in with just your phone number
          </li>
          <li className="flex items-center gap-2 text-[13px] font-semibold text-white/80">
            <ShieldCheck size={16} aria-hidden="true" className="text-sky-300" />
            Verified student mentors
          </li>
        </ul>
      </div>
    </section>
  );
}
