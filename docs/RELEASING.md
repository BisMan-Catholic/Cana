# Releasing Cana

Cana is a single App Store Connect app (universal purchase) with two platform versions:

- **iOS**: the iPhone and iPad app, which includes the Apple Watch app, the widgets and the iMessage app
- **macOS**: the Mac app

Both share the bundle ID set by `APP_BUNDLE_ID` in `project.yml`.

## One-time setup

### 1. Apple Developer identifiers

In **Certificates, Identifiers & Profiles**:

1. **App IDs:** `APP_BUNDLE_ID`, `APP_BUNDLE_ID.watchkitapp`, `APP_BUNDLE_ID.widgets` and `APP_BUNDLE_ID.messages`.
   - Enable **iCloud (CloudKit)**, **Push Notifications**, **HealthKit** and **App Groups** on the app.
   - Enable **iCloud** and **Push Notifications** on the Watch app.
   - Enable **App Groups** on the widgets.
   - Enable **iCloud (CloudKit)** and **App Groups** on the iMessage app.
   - Automatic signing can create the IDs, but it's clearer to create them yourself.
2. **iCloud container:** `ICLOUD_CONTAINER_ID`. Assign it to the app, the Watch app and the iMessage app.
3. **App group:** `APP_GROUP_ID`. Assign it to the app, the widgets and the iMessage app. On iPhone and iPad the chart's stores live in the app group, so the iMessage app reads the same chart.

### 2. App Store Connect app

1. Go to **Apps → ＋ → New App**, choose **iOS** and **macOS**, and select the app's bundle ID.
2. **Name:** "Cana" may already be taken. If so, a subtitle-style name such as "Cana: NFP Charting" works, and the Home Screen still says Cana (`CFBundleDisplayName`).
3. **Primary category:** Medical or Health & Fitness.
4. **Privacy policy URL:** the GitHub link to [PRIVACY.md](../PRIVACY.md). Apps that use HealthKit must have one.

### 3. Organization setup

The App Store Connect API key, the `ASC_*` and `APPLE_TEAM_ID` organization secrets, the `xcode-27` runner and the `app-store` approval environment are set up once for every BisMan-Catholic app. See **One-time setup** in [BisMan-Catholic/.github](https://github.com/BisMan-Catholic/.github#one-time-setup).

### 4. CloudKit production schema

TestFlight and App Store builds use the **Production** CloudKit environment. It only has record types deployed from Development, including the system `cloudkit.share` type, which Development only gets once a share has been saved. Without it, inviting a spouse or sending a cycle to a provider fails.

1. Connect your iPhone, unlock it, and run:
   ```sh
   TEAM_ID=YOUR_TEAM_ID scripts/setup-cloudkit-schema.sh
   ```
   This installs a Debug copy and launches it in schema setup mode: a throwaway store that creates every record type plus a temporary share, then cleans up. A Debug build's **Settings → Developer → Initialize CloudKit Schema** does the same thing.
2. In the CloudKit Console, go to **Development → Deploy Schema Changes… → Deploy**. The list should include *Create cloudkit.share type*.
3. Reinstall Cana from TestFlight, since the script replaced it with the Debug copy.

Repeat this whenever the Core Data model changes.

## Shipping a version

Releases follow the steps in [BisMan-Catholic/.github](https://github.com/BisMan-Catholic/.github#releases): the release commit bumps `MARKETING_VERSION` and dates the CHANGELOG section, you publish the draft release, and **TestFlight** uploads two builds:

- **iOS:** the iPhone and iPad app, with the Apple Watch app and widgets inside (the run fails if the Watch app is missing)
- **macOS:** the Mac app

then calls **Screenshots** to capture and upload the App Store screenshots of that version.

Before submitting, test sharing between two Apple Accounts and Apple Health on the wife's iPhone. **App Store Release** submits **all** platforms, or just **iOS** or **macOS**; **TestFlight** can also be run by hand for one platform.

## Screenshots

The **Screenshots** workflow runs the screenshot UI tests in screenshot mode: an in-memory chart with three cycles of demo data, with no iCloud or Health.

| Device | Captured |
|---|---|
| iPhone Pro, iPhone Pro Max, 13-inch iPad Pro | Today, Chart, Cycles, Share, Log a day, Sympto-Thermal chart |
| Apple Watch (Ultra, or 46 mm Series) | Today, Log |
| iMessage app (iPhone Pro, Pro Max, 13-inch iPad Pro) | Sending a cycle, choosing a cycle |
| Mac | Today, Chart, Share, Sympto-Thermal chart (each window placed on a 2880×1800 background) |

Run it from **Actions → Screenshots → Run workflow** (the settings are in `.github/workflows/screenshots.yml`):

- **mode: capture** takes new screenshots, attaches them to the run as `app-store-screenshots-X.Y.Z`, then uploads them to App Store Connect, replacing the set for that version. Untick **upload** to only capture.
- **mode: committed** uploads the files in `fastlane/screenshots/en-US` (iOS and Watch, with the iMessage app's in `en-US/iMessage`) and `fastlane/screenshots-mac/en-US` (Mac) as they are. This also runs automatically when those folders change on `main`. Use it after editing screenshots by hand: download the artifact, edit, commit.

fastlane works out each device from the pixel size. If it doesn't know a brand-new size yet, the upload step fails while the images stay attached to the run, and you can drag them into App Store Connect instead. An empty folder is never uploaded, because that would delete the screenshots already in App Store Connect. fastlane doesn't handle iMessage sizes, so `scripts/upload_imessage_screenshots.py` uploads those with the App Store Connect API after deliver.

To change the demo data, edit `App/Shared/ScreenshotMode.swift`. To change which screens are captured, edit the tests in `UITests/`.

## Before the first submission

In App Store Connect:

- **Description, keywords, support URL.** Mention Apple Health in the description: apps that use HealthKit must say so.
- **App Privacy:** "Data Not Collected". Everything stays in the user's iCloud and Health, and the developer receives nothing.
- **Review notes:**
  - Cana is a charting tool for natural family planning methods taught by certified instructors. It's not a medical device, and it doesn't make contraceptive claims. Fertility phases are labeled as suggestions from each method's published rules.
  - Sharing needs two Apple Accounts. One account is the wife's, and only her iPhone writes to Apple Health. Nothing is read from Health.
  - To review without onboarding: choose "I'm charting for myself" and pick any method.
- **Age rating:** answer the medical/treatment information question.
- **EU trader status** under Business, needed to distribute in the EU.
