/** UNI-43 — Android App Links: lets https://uniscope.in/r/CODE open the
 * installed Uniscope app instead of this website.
 *
 * Android only trusts this when it lists the SHA-256 fingerprint of the key
 * the Play Store signs the app with (Play Console → Test and release → App
 * integrity → App signing key certificate). Set it in the Vercel env var
 * ANDROID_APP_SHA256 (comma-separate several, e.g. upload + Play keys).
 * ANDROID_APP_SHA256_KEY is read too: that is the name it was saved under in
 * Vercel, and a "sensitive" variable there cannot be renamed.
 * Until then the list is empty and links keep opening the website, which
 * still sends people to Google Play — nothing breaks. */
export const dynamic = "force-dynamic";

const ANDROID_PACKAGE = "in.uniscope.app";

export function GET() {
  const fingerprints = (
    process.env.ANDROID_APP_SHA256 || process.env.ANDROID_APP_SHA256_KEY || ""
  )
    .split(",")
    .map((f) => f.trim().toUpperCase())
    .filter(Boolean);

  const body = fingerprints.length
    ? [
        {
          relation: ["delegate_permission/common.handle_all_urls"],
          target: {
            namespace: "android_app",
            package_name: ANDROID_PACKAGE,
            sha256_cert_fingerprints: fingerprints,
          },
        },
      ]
    : [];

  return Response.json(body, { headers: { "Cache-Control": "public, max-age=3600" } });
}
