# Cana for Android

A preview of Cana on Android. It signs in to the same iCloud account as Cana on iPhone, iPad and
Mac and shows the same chart: every cycle with its stamps, Peak, phases, notation and temperature
graph, worked out by the same method rules. It reads the chart and doesn't change it yet, so
charting stays in the Apple app for now.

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

Nothing is kept on the phone but the sign-in token: the chart is read fresh from iCloud.

### Why it doesn't chart yet

Writing means creating and changing records in Core Data's mirroring format from outside Core Data.
That format is documented, but a record the Apple app can't import could stop iCloud sync on every
device that has the chart. Writes come next, once reading works against real charts: days first,
checked in the Development environment before Production.

## Setup

### CloudKit Console (one time)

1. Open [CloudKit Console](https://icloud.developer.apple.com/dashboard), pick the container
   `iCloud.com.bismanautomations.cana` and the **Production** environment.
2. Under **Tokens & Keys** (API Access), add an **API token**. Name it for Android, and set its
   **Sign In Callback** to a URL on a domain you control, such as
   `https://example.com/cana-android-sign-in`. The page doesn't have to exist: the app catches it.
3. Leave **Allowed Origins** open (the app isn't a web page, so it sends no origin to match).

### Building

Requires JDK 21 and the Android SDK (Android Studio installs both).

Put the token and callback in `~/.gradle/gradle.properties`, never in this repo:

```
canaCloudKitApiToken=YOUR_API_TOKEN
canaCloudKitCallbackUrl=https://example.com/cana-android-sign-in
```

Then, from this folder:

```sh
./gradlew test                 # core tests (rules, iCloud client)
./gradlew :app:assembleDebug   # the app
```

Without a token the app still builds, and says iCloud isn't set up. Pass
`-PcanaCloudKitEnvironment=development` to try the Development environment.

CI (**Android build**) runs the tests, lint and both builds with the shared workflow in
[BisMan-Catholic/.github](https://github.com/BisMan-Catholic/.github). It builds without a token.

## Requirements

Android 8 or later, and an Apple Account with Cana's chart in iCloud. Accounts with
**Advanced Data Protection** need **Access iCloud Data on the Web** turned on (Settings → your name
→ iCloud on the iPhone).
