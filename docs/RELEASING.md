# Releasing Cana

Cana is a single App Store Connect app (universal purchase) with two platform versions:

- **iOS**: the iPhone and iPad app, which includes the Apple Watch app and the widgets
- **macOS**: the Mac app

Both share the bundle ID set by `APP_BUNDLE_ID` in `project.yml`.

## One-time setup

### 1. Apple Developer identifiers

In **Certificates, Identifiers & Profiles**:

1. **App IDs:** `APP_BUNDLE_ID`, `APP_BUNDLE_ID.watchkitapp` and `APP_BUNDLE_ID.widgets`.
   - Enable **iCloud (CloudKit)**, **Push Notifications**, **HealthKit** and **App Groups** on the app.
   - Enable **iCloud** and **Push Notifications** on the Watch app.
   - Enable **App Groups** on the widgets.
   - Automatic signing can create the IDs, but it's clearer to create them yourself.
2. **iCloud container:** `ICLOUD_CONTAINER_ID`. Assign it to the app and the Watch app.
3. **App group:** `APP_GROUP_ID`. Assign it to the app and the widgets.

### 2. App Store Connect app

1. Go to **Apps → ＋ → New App**, choose **iOS** and **macOS**, and select the app's bundle ID.
2. **Name:** "Cana" may already be taken. If so, a subtitle-style name such as "Cana: NFP Charting" works, and the Home Screen still says Cana (`CFBundleDisplayName`).
3. **Primary category:** Medical or Health & Fitness.
4. **Privacy policy URL:** the GitHub link to [PRIVACY.md](../PRIVACY.md). Apps that use HealthKit must have one.

### 3. App Store Connect API key

1. In App Store Connect, go to **Users and Access → Integrations → App Store Connect API**.
2. Under **Team Keys**, click **＋**. Give the key the **Admin** role, since Xcode uses it to create distribution certificates and profiles in the cloud.
3. Download the `.p8` file. Apple only lets you download it once.
4. Note the **Key ID** and the **Issuer ID**.

You can reuse the key from Two Cents if it lives in the same Apple Developer team.

### 4. GitHub secrets

Go to **Settings → Secrets and variables → Actions**:

| Secret | Value |
|---|---|
| `ASC_KEY_ID` | The Key ID |
| `ASC_ISSUER_ID` | The Issuer ID |
| `ASC_KEY_P8` | The full contents of the `.p8` file, including the BEGIN/END lines |
| `APPLE_TEAM_ID` | Your 10-character Team ID |

### 5. Runner

Every job except the Linux tests runs on `xcode-27`, a GitHub-hosted larger macOS runner set up at the organization level. Larger runners belong to one org, so the **BisMan-Catholic** org needs its own:

1. Go to **Settings → Actions → Runners → New runner → New GitHub-hosted runner**.
2. Choose a macOS image that has Xcode 27, and name the runner `xcode-27`. Use the same settings as in bisman-automations.
3. Allow the Cana (and Two Cents) repositories to use it. Larger runners need a paid org plan.

Mac screenshots drive the Mac app through UI tests. GitHub-hosted macOS runners allow UI automation by default. If you ever use a self-hosted Mac instead, run `sudo automationmodetool enable-automationmode-without-authentication` on it once. Without it, only the Mac screenshot step fails.

### 6. Approval gate (recommended)

Under **Settings → Environments**, create `app-store` and add yourself as a **required reviewer**.

### 7. CloudKit production schema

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

1. Update `MARKETING_VERSION` in `project.yml` and add a section to `CHANGELOG.md`.
2. Merge to `main`. The **Draft Release** workflow creates (or refreshes) a draft release tagged `vX.Y.Z` whose notes are only that version's CHANGELOG section plus a Full Changelog link. It reruns whenever `CHANGELOG.md` or `project.yml` changes on `main`, and you can run it by hand from the Actions tab.
3. **Review the draft and publish it.** Publishing pushes the tag, and the **TestFlight** workflow then:
   - archives and uploads the iOS app (with the Watch app and widgets) and the Mac app. The build number is the run number.
   - calls the **Screenshots** workflow, which captures and uploads the App Store screenshots.
4. Test the builds in TestFlight, including sharing between two Apple Accounts and Apple Health on the wife's iPhone.
5. Go to **Actions → App Store Release → Run workflow**. Enter the version, plus the build number if you don't want the latest, and pick **both**, **ios** or **macos**. Tick **auto_release** to go live as soon as Apple approves.

You can also run **TestFlight** by hand from the Actions tab and choose a platform.

## Screenshots

The **Screenshots** workflow runs the screenshot UI tests in screenshot mode: an in-memory chart with three cycles of demo data, with no iCloud or Health.

| Device | Captured |
|---|---|
| iPhone Pro, iPhone Pro Max, 13-inch iPad Pro | Today, Chart, Cycles, Share, Log a day, Sympto-Thermal chart |
| Apple Watch (Ultra, or 46 mm Series) | Today, Log |
| Mac | Today, Chart, Share, Sympto-Thermal chart (each window placed on a 2880×1800 background) |

Run it from **Actions → Screenshots → Run workflow**:

- **mode: capture** takes new screenshots, attaches them to the run as `app-store-screenshots-X.Y.Z`, then uploads them to App Store Connect, replacing the set for that version. Untick **upload** to only capture.
- **mode: committed** uploads the files in `fastlane/screenshots/en-US` (iOS and Watch) and `fastlane/screenshots-mac/en-US` (Mac) as they are. This also runs automatically when those folders change on `main`. Use it after editing screenshots by hand: download the artifact, edit, commit.

fastlane works out each device from the pixel size. If it doesn't know a brand-new size yet, the upload step fails while the images stay attached to the run, and you can drag them into App Store Connect instead. An empty folder is never uploaded, because that would delete the screenshots already in App Store Connect.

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
