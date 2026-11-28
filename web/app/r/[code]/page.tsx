import type { Metadata } from "next";
import { SiteNav } from "../../../components/SiteNav";
import { SiteFooter } from "../../../components/SiteFooter";
import { InviteLanding } from "../../../components/InviteLanding";
import { fetchInviteForPreview, normalizeReferralCode, SITE_URL } from "../../../lib/referral";

type Props = { params: Promise<{ code: string }> };

const DESCRIPTION =
  "Join Uniscope as a PG mentor and guide students about your college. Use the invite code when you sign up.";

/** Link previews (WhatsApp, iMessage, Telegram…): "<name> invited you to
 * Uniscope" with a generated card image (./opengraph-image.tsx). */
export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const code = normalizeReferralCode((await params).code);
  const invite = await fetchInviteForPreview(code);
  const title = invite ? `${invite.referrerName} invited you to Uniscope` : "You're invited to Uniscope";
  const image = `/r/${code}/opengraph-image`;
  return {
    metadataBase: new URL(SITE_URL),
    title,
    description: DESCRIPTION,
    // Personal invite links shouldn't show up in search results.
    robots: { index: false, follow: false },
    openGraph: {
      title,
      description: DESCRIPTION,
      url: `/r/${code}`,
      siteName: "Uniscope",
      images: [{ url: image, width: 1200, height: 630, alt: title }],
      locale: "en_IN",
      type: "website",
    },
    twitter: { card: "summary_large_image", title, description: DESCRIPTION, images: [image] },
  };
}

/** UNI-43 — uniscope.in/r/CODE, the link people share from Refer & Earn. */
export default async function InvitePage({ params }: Props) {
  const { code } = await params;
  return (
    <>
      <SiteNav />
      <main>
        <InviteLanding code={normalizeReferralCode(code)} />
      </main>
      <SiteFooter />
    </>
  );
}
