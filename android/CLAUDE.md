# Cana for Android: notes for Claude and other coding agents

The Android app for Cana, inside the Cana repo next to the Apple app. Read the top-level
`CLAUDE.md` first: its shared rules (commits, pushes, personal details, privacy) apply here too.
Run Gradle from `android/`.

## Layout

- `core/`: plain Kotlin/JVM, no Android. `Observation.kt`, `Method.kt`, `Interpretation.kt`,
  `Rules.kt`, `ChartText.kt`: a line-by-line port of CanaKit (`../Packages/CanaKit`), with its
  tests in `RulesTest.kt`. `CloudKit.kt`: the CloudKit Web Services client. `CanaCloud.kt`: turns
  Core Data's mirrored records into charts, and charted days back into records (`CanaWrites`).
  `DemoCharts.kt`: the made-up charts for the Play screenshots (the App Store screenshots' data).
- `app/`: the Android app (Jetpack Compose). `AppModel` (state), `ui/` screens (`DayEditor` charts a day), `data/SecureStore`
  (the iCloud sign-in token, encrypted with an Android Keystore key).
- `app/src/androidTest/`: `PlayStoreScreenshotsTest`, which the **Google Play assets** workflow runs
  through `scripts/capture_play_store_screenshots.sh`. It opens debug builds on a `StoreScene`
  (`MainActivity.EXTRA_STORE_SCENE`), which shows `DemoCharts` and never reads, writes or signs in
  to iCloud. Release builds ignore it. Keep the scene names, screenshot file names and the capture
  script's `SCREEN_NAMES` in step.
- `scripts/`: the Play listing scripts the shared Google Play assets workflow calls, and
  `CHANGELOG.md`: the Android release notes the Google Play workflow checks on `android-v*` tags.

## Identifiers

Application ID `com.bismancatholic.cana`. It never changes after the first Play Store release.
The iCloud container is the Apple app's, `iCloud.com.bismanautomations.cana`.

## Checks

```
./gradlew test
./gradlew :app:lintDebug :app:assembleDebug :app:bundleRelease
```

Google's Maven repository and the Android SDK are needed for the `app` module. Where they can't be
reached, run the `core` tests alone and say the app wasn't built.

## Conventions

- Keep `core` in step with CanaKit: when the Apple app's rules, notation or `DayEntry` change,
  port the change and its tests here in the same pull request.
- The Core Data model is the CloudKit schema: record type `CD_<Entity>`, field `CD_<attribute>`,
  a to-one relationship is a field holding the related record's name, and a value too large for a
  record moves to `CD_<attribute>_ckAsset`. Read those names, never rename them.
- Debug builds chart (write days and cycle starts) in the Development environment; release builds
  only read. `CanaWrites` in `CanaCloud.kt` builds the writes field by field from the Core Data
  model, with change tags so another device's change is never overwritten. Writes are allowed only
  when `BuildConfig.CHARTING` is on and the environment is Development (`CloudKitConfig.canWrite`).
  Don't turn them on for release builds, or write any other record type, until Donavan has checked
  with a debug iPhone build that Core Data imports what Android writes: a record Core Data can't
  import can stop sync on every device. When the Core Data model changes, update `CanaWrites` and
  `WritesTest` with it.
- Debug builds read the CloudKit Development environment with `CLOUDKIT_API_TOKEN_DEV`, release
  builds Production with `CLOUDKIT_API_TOKEN`, both with `CLOUDKIT_CALLBACK_URL`. These never go in
  git (`~/.gradle/gradle.properties`, `-P`, or environment variables of the same names). The debug
  build's app ID is `com.bismancatholic.cana.debug` and its name Cana Dev.
- Nothing but the sign-in token is stored on the phone, and nothing is backed up. Keep
  `../PRIVACY.md` in step with what the app reads, and the Play Console data safety form with it.
- No analytics, ads or tracking. Libraries are AndroidX, Kotlin and OkHttp. Ask before adding
  another.
- The app supports Android 8 (API 26) and later.
- The version is `ckVersionName` in `gradle.properties` (the shared Android workflows read that
  name). CI sets the version code to the workflow run number, so never bump it by hand.
