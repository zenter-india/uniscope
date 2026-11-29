import { ImageResponse } from "next/og";
import { fetchInviteForPreview, normalizeReferralCode } from "../../../lib/referral";

/** The card WhatsApp & co. show for an invite link: who invited you, the
 * code, and what Uniscope is. 1200×630 is the standard preview size. */
export const size = { width: 1200, height: 630 };
export const contentType = "image/png";
export const alt = "You're invited to Uniscope";

export default async function Image({ params }: { params: Promise<{ code: string }> }) {
  const code = normalizeReferralCode((await params).code);
  const invite = await fetchInviteForPreview(code);
  const name = invite?.referrerName;

  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
          padding: "64px 72px",
          background: "linear-gradient(135deg, #071539 0%, #12296b 100%)",
          color: "white",
          fontFamily: "sans-serif",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 18 }}>
          <div
            style={{
              width: 64,
              height: 64,
              borderRadius: 16,
              background: "#ddb05a",
              color: "#071539",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              fontSize: 40,
              fontWeight: 800,
            }}
          >
            U
          </div>
          <div style={{ fontSize: 38, fontWeight: 800 }}>Uniscope</div>
        </div>

        <div style={{ display: "flex", flexDirection: "column" }}>
          {/* Each line is its own flex row — the image renderer (Satori) needs
              explicit blocks, or the two lines are laid out on top of each other. */}
          {name ? (
            <div style={{ display: "flex", flexDirection: "column" }}>
              <div style={{ display: "flex", fontSize: 68, fontWeight: 700, color: "#ddb05a", lineHeight: 1.1 }}>
                {name}
              </div>
              <div style={{ display: "flex", fontSize: 60, fontWeight: 700, lineHeight: 1.15 }}>
                invited you to Uniscope
              </div>
            </div>
          ) : (
            <div style={{ display: "flex", fontSize: 64, fontWeight: 700 }}>You&apos;re invited to Uniscope</div>
          )}
          <div style={{ marginTop: 22, fontSize: 30, color: "rgba(255,255,255,0.8)" }}>
            Join as a PG mentor and guide students about your college.
          </div>
        </div>

        {name ? (
          <div style={{ display: "flex", alignItems: "center", gap: 18 }}>
            <div style={{ fontSize: 26, color: "rgba(255,255,255,0.75)" }}>Invite code</div>
            <div
              style={{
                fontSize: 36,
                fontWeight: 800,
                letterSpacing: 4,
                padding: "10px 22px",
                borderRadius: 14,
                background: "rgba(255,255,255,0.12)",
                border: "2px solid rgba(255,255,255,0.25)",
              }}
            >
              {code}
            </div>
          </div>
        ) : (
          <div style={{ fontSize: 26, color: "rgba(255,255,255,0.75)" }}>uniscope.in</div>
        )}
      </div>
    ),
    size,
  );
}
