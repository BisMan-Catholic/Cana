# Releasing Cana

Cana is a single App Store Connect app (universal purchase) with two platform versions:

- **iOS**: the iPhone and iPad app, which includes the Apple Watch app, the widgets and the iMessage app
- **macOS**: the Mac app, which includes its own widgets

Both share the bundle ID set by `APP_BUNDLE_ID` in `project.yml`.

## One-time setup

### 1. Apple Developer identifiers

In **Certificates, Identifiers & Profiles**:

1. **App IDs:** `APP_BUNDLE_ID`, `APP_BUNDLE_ID.watchkitapp`, `APP_BUNDLE_ID.watchkitapp.widgets`, `APP_BUNDLE_ID.widgets` and `APP_BUNDLE_ID.messages`.
   - Enable **iCloud (CloudKit)**, **Push Notifications**, **HealthKit**, **App Groups** and **Time Sensitive Notifications** on the app.
   - Enable **iCloud**, **Push Notifications** and **App Groups** on the Watch app, and **App Groups** on the Watch face widgets (`.watchkitapp.widgets`).
   - Enable **App Groups** on the widgets. The iPhone and Mac widgets share this one App ID, as the iPhone and Mac apps share theirs.
   - Enable **iCloud (CloudKit)** and **App Groups** on the iMessage app.
   - Automatic signing can create the IDs, but it's clearer to create them yourself.
2. **iCloud container:** `ICLOUD_CONTAINER_ID`. Assign it to the app, the Watch app and the iMessage app.
3. **App group:** `APP_GROUP_ID`. Assign it to the app, the widgets, the iMessage app, the Watch app and the Watch face widgets. On iPhone and iPad the chart's stores live in the app group, so the iMessage app reads the same chart. On the Mac and Apple Watch, the app hands the widgets what to show through it.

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

Each version has its own release branch, such as `release/1.2` for 1.2.0, made from `main`. Work for that version goes into the release branch by pull request, and `main` keeps matching what's on the App Store until the version is ready.

### Starting a version

1. Make the branch from `main`: `git switch -c release/X.Y origin/main`.
2. On the branch, set `MARKETING_VERSION` in `project.yml` to the new version and add its CHANGELOG section, `## [X.Y.Z] - Unreleased`, so TestFlight builds carry the new version.
3. Point each feature or fix pull request for that version at the release branch.

### TestFlight builds

New builds come from running the workflow by hand, not from pushing. Run **Actions → TestFlight → Run workflow**, pick the release branch under **Use workflow from**, and leave **version** blank (or pick one platform). It builds that branch with its `MARKETING_VERSION`, and the build number goes up with every run, so App Store Connect takes each one as a new build of that version. Each run uploads two builds:

- **iOS:** the iPhone and iPad app, with the Apple Watch app and widgets inside (the run fails if the Watch app is missing)
- **macOS:** the Mac app, with its widgets inside

then calls **Screenshots** to capture and upload the App Store screenshots of that version. The upload is skipped with a warning while the version isn't in App Store Connect yet, or is in review.

This works until that version is released on the App Store; after that, start the next version.

### Releasing the version

When the version is ready for the App Store:

1. Open a pull request from the release branch into `main` and merge it.
2. On `main`, date the version's CHANGELOG section (`## [X.Y.Z] - YYYY-MM-DD`) and push. **Draft release** creates the draft `vX.Y.Z`.
3. Publish the draft release. Publishing creates the tag, and **TestFlight** builds the tag from `main`. Its release check fails unless the tag matches `project.yml`, the CHANGELOG section is dated and the tag is on `main`.
4. Delete the release branch.

The rest follows the steps in [BisMan-Catholic/.github](https://github.com/BisMan-Catholic/.github#releases).

A fix that goes straight to `main` without a version bump leaves a draft for the next patch version that says its CHANGELOG section is missing. Leave it unpublished.

If the change touched the Core Data model, deploy the CloudKit schema to Production (see **CloudKit production schema** above) before testing the build.

### Submitting

Before submitting, test sharing between two Apple Accounts and Apple Health on the wife's iPhone. **App Store Release** submits **all** platforms, or just **iOS** or **macOS**.

## Screenshots

The **Screenshots** workflow runs the screenshot UI tests in screenshot mode: an in-memory chart with three cycles of demo data, with no iCloud or Health.

| Device | Captured |
|---|---|
| iPhone Pro Max, 13-inch iPad Pro | Today, Chart, Cycles, Share, Log a day, Sympto-Thermal chart |
| Apple Watch (Ultra, or 46 mm Series) | Today, Log |
| iMessage app (iPhone Pro Max, 13-inch iPad Pro) | Sending a cycle, choosing a cycle |
| Mac | Today, Chart, Share, Sympto-Thermal chart (each window placed on a 2880×1800 background) |

Run it from **Actions → Screenshots → Run workflow** (the settings are in `.github/workflows/screenshots.yml`):

- **mode: capture** takes new screenshots, attaches them to the run as `app-store-screenshots-X.Y.Z`, then uploads them to App Store Connect, replacing the set for that version. Untick **upload** to only capture.
- **mode: committed** uploads the files in `fastlane/screenshots/en-US` (iOS and Watch, with the iMessage app's in `en-US/iMessage`) and `fastlane/screenshots-mac/en-US` (Mac) as they are. This also runs automatically when those folders change on `main`. Use it after editing screenshots by hand: download the artifact, edit, commit.

fastlane works out each device from the pixel size. If it doesn't know a brand-new size yet, the upload step fails while the images stay attached to the run, and you can drag them into App Store Connect instead. An empty folder is never uploaded, because that would delete the screenshots already in App Store Connect. fastlane doesn't handle iMessage sizes, so the shared Screenshots workflow (`imessage-screenshots: true`) uploads those with the App Store Connect API after deliver.

To change the demo data, edit `App/Shared/ScreenshotMode.swift`. To change which screens are captured, edit the tests in `UITests/`.

## Before the first submission

The app already has what App Review checks in the binary: a privacy manifest (`PrivacyInfo.xcprivacy`), Health usage text that lists what's saved, the export compliance key (`ITSAppUsesNonExemptEncryption = NO`), icons for every platform, and **Privacy Policy** and **Support** links in **Settings**. The rest is entered in App Store Connect:

- **App Information**
  - **Privacy Policy URL:** `https://github.com/BisMan-Catholic/Cana/blob/main/PRIVACY.md` (the same link as in Settings).
  - **Category:** Health & Fitness or Medical. Use the same one on iOS and Mac.
  - **Content Rights:** Cana uses no third-party content.
  - **Age Rating:** answer the medical or treatment information question. Cana can log intercourse for the chart, which is health tracking, not sexual content.
- **Pricing and Availability:** free. Under Business, set your **EU trader status** to distribute in the EU.
- **App Privacy:** "Data Not Collected". Everything stays in the user's iCloud and Health, and the developer receives nothing.
- **Each platform's version page**
  - **Description:** say that Cana saves your chart to Apple Health (apps that use HealthKit must say so) and that it's a charting tool, not a medical device. Make no contraceptive or effectiveness claims.
  - **Keywords, support URL** (`https://github.com/BisMan-Catholic/Cana/issues`), **copyright** (`2026 BisMan Catholic`).
  - **Screenshots:** iPhone, iPad, Apple Watch, iMessage app and Mac, from the **Screenshots** workflow.
  - **Build:** pick the TestFlight build to submit.
  - **App Review Information:** no sign-in is needed, so leave the demo account empty. Add a contact, and these notes:
    - Cana is a charting tool for natural family planning methods taught by certified instructors. It's not a medical device, and it doesn't make contraceptive claims. Fertility phases are labeled as suggestions from each method's published rules.
    - There are no Cana accounts; charts sync and are shared through the user's own iCloud account.
    - Sharing needs two Apple Accounts. One account is the wife's, and only her iPhone writes to Apple Health. The only Health data Cana reads is basal and body temperature, on her iPhone or iPad, and only if she turns on **Settings › Apple Health › Show temperatures from Apple Health**. Only the reading she picks is saved.
    - The daily reminder's **Ring as an alarm** setting (Settings › Reminders, iPhone and iPad) is off by default. Cana asks for permission to set alarms only when it's turned on.
    - To review without onboarding: choose "I'm charting for myself" and pick any method.
    - The iMessage app is in the Messages app drawer once Cana is installed.
