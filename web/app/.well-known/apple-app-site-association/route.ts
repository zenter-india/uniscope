/** UNI-43 — iOS Universal Links: lets https://uniscope.in/r/CODE open the
 * installed Uniscope app instead of this website. Apple fetches this file
 * (served as JSON, no redirect) when the app is installed. Only the /r/
 * referral links are claimed — every other page stays on the website.
 *
 * App ID = Apple Team ID + bundle ID (mobile_flutter/ios project). The app
 * also needs the Associated Domains capability on its App ID in the Apple
 * Developer portal for this to take effect. */
export const dynamic = "force-static";

const APP_ID = "H5G7S347ZN.com.uniscope.uniscopeMobile";

export function GET() {
  return Response.json({
    applinks: {
      details: [
        {
          appIDs: [APP_ID],
          components: [{ "/": "/r/*", comment: "Refer & Earn invite links" }],
        },
      ],
    },
  });
}
