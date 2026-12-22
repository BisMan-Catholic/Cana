# Cana for Android

A preview of Cana on Android. It signs in to the same iCloud account as Cana on iPhone, iPad and
Mac and shows the same chart: every cycle with its stamps, Peak, phases, notation and temperature
graph, worked out by the same method rules. Debug builds (Cana Dev) can also chart days, in
iCloud's Development environment only; release builds read the chart and don't change it yet.

## How it reaches iCloud

Cana has no server. The Apple app syncs through Core Data's CloudKit mirroring, and this app reads
those same records through **CloudKit Web Services**, Apple's REST interface for reaching an app's
iCloud container from other platforms:

1. **Sign in.** The app asks CloudKit who's signed in, gets Apple's sign-in page back, and opens it
   in a web view. The person signs in there with their Apple Account (Cana never sees the
   password). Apple then sends the page to the API token's sign-in callback URL with a web sign-in
   token on it, which the app catches before the page loads. The token is stored encrypted with a
   key from the Android Keystore. It lasts 30 minutes, or two weeks with **Keep me signed in**.
2. **Read.** The app lists the zones in the account's private database (its own charts, including
   the zone Core Data makes when a chart is shared) and its shared database (a chart a spouse
   shared with it), then reads each zone's records through its change history, which needs no
   query indexes. It reads `CD_CDChart`, `CD_CDDay` and `CD_CDCycle`: the same `CDChart`,
   `CDDay` and `CDCycle` objects the Apple app syncs, each day's `DayEntry` JSON included.
3. **Show.** `core/` holds a line-by-line Kotlin port of CanaKit's models and method rules
   (`Packages/CanaKit`), with the CanaKit tests ported too, so both apps show the same answers.

4. **Chart (debug builds only).** Saving a day writes it the way Core Data's mirroring would: a
   changed day updates only `CD_payload`, `CD_revision`, `CD_updatedAt` and `CD_updatedByRole`
   on the existing `CD_CDDay` record, sent with its change tag; a new day is a complete `CD_CDDay`
   record (with `CD_entityName`, `CD_id` and `CD_chart`) in the chart's zone; a cleared day
   deletes its record; and **First day of a new cycle** adds or deletes a `CD_CDCycle` record.
   They're saved together, all or nothing. Field types are copied from records the Apple app wrote
   in the same zone. If the day changed on another device since the chart loaded, iCloud refuses the
   save and the app reloads to show the latest.

Nothing is kept on the phone but the sign-in token: the chart is read fresh from iCloud.

### Why charting is limited to debug builds

A record the Apple app can't import could stop iCloud sync on every device that has the chart, so
charting stays in debug builds, which write only to the Development environment, until a debug
build of the Apple app has shown that it imports what Android writes. To check:

1. Chart a few days in Cana Dev on Android: a new day, a changed day, a cleared day and a first day
   of a new cycle.
2. Open a debug build of Cana on iPhone (from Xcode, signed in to the same Apple Account) and check
   that those days show up, then chart a day there and check that Cana Dev shows it after
   **Refresh**.
3. In the Apple app, **Settings › iCloud Sync** should show imports finishing without errors.

Turning charting on for release builds, once that check passes, means changing `CHARTING` in
`app/build.gradle.kts`, `canChart` in `AppModel` and passing `productionWritesAllowed` to
`CloudKitConfig`: each one alone keeps release builds from writing to Production.

## Setup

### CloudKit Console (one time)

Each build type reads its own CloudKit environment, as Xcode builds do: **debug** builds read
**Development** (what debug builds of the Apple app chart), and **release** builds read
**Production** (TestFlight and App Store data). An API token works only in its own environment, so
make one in each:

1. Open [CloudKit Console](https://icloud.developer.apple.com/dashboard) and pick the container
   `iCloud.com.bismanautomations.cana`.
2. In the **Development** environment, under **Tokens & Keys** (API Access), add an **API token**
   for Android. Set its **Sign In Callback** to a URL on a domain you control, such as
   `https://example.com/cana-android-sign-in`. The page doesn't have to exist: the app catches it.
   Leave **Allowed Origins** open (the app isn't a web page, so it sends no origin to match).
3. Do the same in the **Production** environment, with the same callback URL.

### Building

Requires JDK 21 and the Android SDK (Android Studio installs both).

Put the tokens and callback in `~/.gradle/gradle.properties`, never in this repo (or pass them
with `-P`, or set environment variables of the same names):

```
CLOUDKIT_API_TOKEN_DEV=YOUR_DEVELOPMENT_API_TOKEN
CLOUDKIT_API_TOKEN=YOUR_PRODUCTION_API_TOKEN
CLOUDKIT_CALLBACK_URL=https://example.com/cana-android-sign-in
```

Then, from this folder:

```sh
./gradlew test                 # core tests (rules, iCloud client)
./gradlew :app:assembleDebug   # Cana Dev: Development data
./gradlew :app:assembleRelease # Cana: Production data
```

The debug build is called **Cana Dev** and has its own app ID (`com.bismancatholic.cana.debug`), so
it keeps its own iCloud sign-in and can sit next to the release build on one phone. A build without
its token still builds, and says iCloud isn't set up.

CI (the **Build** workflow's Android job) runs the tests, lint and both builds with the shared workflow in
[BisMan-Catholic/.github](https://github.com/BisMan-Catholic/.github). It passes the repository
secrets `CLOUDKIT_API_TOKEN_DEV`, `CLOUDKIT_API_TOKEN` and `CLOUDKIT_CALLBACK_URL` to the build
(as the shared workflow's `GRADLE_PROPERTIES` secret), so the **debug-apk** artifact it keeps is
Cana Dev, ready to sign in to Development. Pull requests from forks build without them.

## Google Play

Two workflows put the app on Google Play. Both call the shared workflows in
[BisMan-Catholic/.github](https://github.com/BisMan-Catholic/.github), as Cathedral Knights does:

- **Google Play** (`.github/workflows/android-play.yml`) runs when an `android-v<version>` tag is
  pushed, or by hand. On a tag it first checks that the tag matches `ckVersionName` in
  `gradle.properties`, that `CHANGELOG.md` here has a dated section for it, and that the tag is on
  main. It then builds the release bundle (Production iCloud, read-only), signs it with the upload
  key, keeps it as the run's **signed-release-aab** artifact for 30 days, and uploads it to the
  **internal testing** track as a draft. The version code is the run number. Moving a build to a
  wider track stays a step in Play Console. Android tags start with `android-`, so they never start
  TestFlight, which runs on the Apple apps' `v*` tags.
- **Google Play assets** (`.github/workflows/android-play-assets.yml`), run by hand, makes the
  listing's 512 px icon and 1024 x 500 feature graphic from the Apple app's icon and mark
  (`scripts/generate_play_store_graphics.py`), then takes screenshots on phone, 7-inch and 10-inch
  tablet and foldable emulators (`scripts/capture_play_store_screenshots.sh`) and checks them
  against Play's limits (`scripts/validate_play_store_screenshots.py`). The screenshots come from
  `PlayStoreScreenshotsTest`, which opens the debug build with made-up charts (`DemoCharts` in
  `core/`, the same couple and cycles as the App Store screenshots) and never touches iCloud. Only
  debug builds can show them. The run keeps the assets as an artifact and never uploads them.

### Secrets

| Secret | Where | Value |
| --- | --- | --- |
| `PLAY_UPLOAD_KEYSTORE` | Organization | The upload keystore (`.jks`), base64-encoded |
| `PLAY_UPLOAD_KEYSTORE_PASSWORD` | Organization | Its password |
| `PLAY_UPLOAD_KEY_ALIAS` | Organization | The upload key's alias |
| `PLAY_UPLOAD_KEY_PASSWORD` | Organization | The upload key's password |
| `PLAY_SERVICE_ACCOUNT_JSON` | Organization | The JSON key of the Google Cloud service account that uploads to Play |
| `CLOUDKIT_API_TOKEN` | This repository | The Production API token (already set for the Build workflow) |
| `CLOUDKIT_CALLBACK_URL` | This repository | The sign-in callback URL (already set for the Build workflow) |

The five organization secrets are the ones Cathedral Knights already uses, so Cana uploads with the
same upload key, which Play allows. If they're limited to selected repositories, add Cana to each.
The Play workflow hands the two CloudKit secrets to the release build, so the bundle on Play can
sign in to Production iCloud. A name that's missing shows as a warning in the run's log.

### Play Console (one time)

1. **Create the app:** Cana, an app, free. Leave **Play App Signing** on, so Google keeps the app
   signing key and the upload key can be replaced if it's ever lost.
2. **Service account:** under **Users and permissions**, give the service account behind
   `PLAY_SERVICE_ACCOUNT_JSON` access to Cana, with permission to release to testing tracks.
3. **First bundle by hand:** Play takes uploads from the workflow only once the app has a bundle.
   Run **Google Play** by hand, download its **signed-release-aab** artifact (the upload step fails
   on this first run, after the artifact is kept), and upload it under **Testing › Internal testing**.
   That bundle fixes the package name as `com.bismancatholic.cana`. Every later run uploads by
   itself.
4. **App content:** a privacy policy URL (`https://YOUR_PRIVACY_POLICY_URL`, from `PRIVACY.md`),
   the **Health apps** declaration (Cana charts menstrual and reproductive health), the **Data
   safety** form (Cana has no server and no ads or analytics; the chart and the sign-in go only
   to Apple's iCloud, encrypted in transit), the content rating questionnaire, the target
   audience (adults) and **App access**: the app needs a sign-in, so give Play's reviewers an
   Apple Account with a chart in Production (`YOUR_REVIEW_APPLE_ACCOUNT`) and how to sign in.
5. **Store listing:** the descriptions, and the icon, feature graphic and screenshots from a
   **Google Play assets** run.
6. **Testers:** add an internal testers list. A personal developer account made after
   November 2023 needs a closed test with at least 12 testers for 14 days before production.

Releasing a version afterwards: set `ckVersionName`, date its section in `CHANGELOG.md`, merge to
main, then push the `android-v<version>` tag.

## Requirements

Android 8 or later, and an Apple Account with Cana's chart in iCloud. Accounts with
**Advanced Data Protection** need **Access iCloud Data on the Web** turned on (Settings → your name
→ iCloud on the iPhone).
