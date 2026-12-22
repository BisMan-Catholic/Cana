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

## Requirements

Android 8 or later, and an Apple Account with Cana's chart in iCloud. Accounts with
**Advanced Data Protection** need **Access iCloud Data on the Web** turned on (Settings → your name
→ iCloud on the iPhone).
