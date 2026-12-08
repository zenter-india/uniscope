# Mobile release builds in GitHub Actions

`.github/workflows/mobile-release.yml` builds the signed Android App Bundle
(`.aab`) and iOS `.ipa` in the cloud. It does the same thing as
`mobile_flutter/scripts/build_android_release.sh` / `build_ios_release.sh`:
production `API_URL`, `GIT_SHA` and `BUILD_TIME` baked in, and a failed build if
`localhost:3001` leaks into the binary.

## Running a release

1. Merge the staging release PR into `feature/flutter-migration`.
2. GitHub → **Actions** → **Mobile release build** → **Run workflow**.
3. Branch: `feature/flutter-migration`.
   - **build_number**: higher than any build ever uploaded to Play Console
     *or* App Store Connect (Play shares one versionCode space across all
     tracks). The version name (e.g. `1.2.3`) still comes from `pubspec.yaml`.
   - **platforms**: both / android / ios.
   - **upload**: off = just build; on = Android goes to the Play Console
     **internal** track as a **draft**, iOS goes to **TestFlight**. Uploads
     are refused from any branch other than `feature/flutter-migration`.
4. When it finishes, download `android-aab-<n>` / `ios-ipa-<n>` from the run's
   **Artifacts** (kept 14 days), or promote the uploaded build in the consoles.
5. Bump `version: X.Y.Z+N` in `mobile_flutter/pubspec.yaml` to the build number
   you used, so local builds don't reuse it.

The workflow only appears under **Actions** once this file is on the default
branch (`main`). Until then it can't be started from the UI.

## Repository secrets

Settings → Secrets and variables → Actions → **New repository secret**.
Never paste any of these into a chat (see CLAUDE.md § Secrets). On a Mac,
`base64 -i FILE | pbcopy` copies a file as base64.

| Secret | What it is | Where to get it |
|---|---|---|
| `ANDROID_KEYSTORE_BASE64` | The upload keystore (`.jks`), base64 | The file `mobile_flutter/android/key.properties` points to on the release Mac |
| `ANDROID_KEYSTORE_PASSWORD` | `storePassword` | `key.properties` |
| `ANDROID_KEY_ALIAS` | `keyAlias` | `key.properties` |
| `ANDROID_KEY_PASSWORD` | `keyPassword` | `key.properties` |
| `GOOGLE_SERVICES_JSON_BASE64` | `mobile_flutter/android/app/google-services.json`, base64 (not committed) | Release Mac, or Firebase console → Project settings → Android app `in.uniscope.app` |
| `IOS_DIST_CERT_P12_BASE64` | Apple **Distribution** certificate + private key as `.p12`, base64 | Keychain Access → My Certificates → "Apple Distribution: … (H5G7S347ZN)" → Export |
| `IOS_DIST_CERT_PASSWORD` | Password chosen when exporting the `.p12` | — |
| `IOS_PROVISIONING_PROFILE_BASE64` | **App Store** provisioning profile for `com.uniscope.uniscopeMobile`, base64 | developer.apple.com → Profiles → + → App Store Connect, using the same Distribution certificate. Must include the app's capabilities (push, in-app purchase, associated domains) |
| `PLAY_SERVICE_ACCOUNT_JSON` | Google Cloud service-account JSON (plain text, not base64) | Play Console → Users and permissions → invite the service account with release permissions for this app |
| `APP_STORE_CONNECT_API_KEY_ID` | API key ID | App Store Connect → Users and Access → Integrations → Team Keys (role: App Manager) |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID | Same page |
| `APP_STORE_CONNECT_API_KEY_P8_BASE64` | The downloaded `AuthKey_<ID>.p8`, base64 | Same page (downloadable once) |
| `SENTRY_DSN` | Optional | Leave unset to keep Sentry a no-op, as in local builds |

Only the first eight are needed to build; the last four are only for uploads.

## How iOS signing works here

The committed Xcode project uses **automatic** signing, which needs an Apple ID
signed in to Xcode. That is fine on a Mac but impossible on a CI runner. The
workflow therefore switches the Runner target to **manual** signing with the
installed App Store profile, **for that run only**, by editing `project.pbxproj`
on the runner. Nothing is committed, and local builds are unchanged. When the
Distribution certificate or profile expires (yearly) or capabilities change,
regenerate the profile and update the two `IOS_*` secrets.

## Notes

- The repository is public, so any signed-in GitHub user can download a run's
  artifacts. They contain only the app itself (plus `mapping.txt`,
  which shows the Android code structure). No keys are uploaded.
- Signing files are written to the runner only for the run and removed at the
  end; the iOS certificate lives in a throwaway keychain.
