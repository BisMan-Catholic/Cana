# Cana: notes for Claude and other coding agents

Natural Family Planning charting for couples: an iPhone/iPad app with an
Apple Watch app, widgets and an iMessage app, and a Mac app (one universal-purchase App Store
app). Six methods (Creighton, Billings, Couple to Couple, Sympto-Thermal,
Marquette, Boston Cross Check), each charted in its own notation. Built with
XcodeGen; shipped through TestFlight and the App Store. Read this before
changing anything.

## Layout

- `project.yml`: the XcodeGen spec. Schemes `Cana` (iOS, embeds `CanaWatch`,
  `CanaWidgets` and `CanaMessages`), `CanaMac` (embeds `CanaMacWidgets`, the
  same widget code built for macOS) and `CanaWatch` (embeds `CanaWatchWidgets`,
  the Watch face widgets from the same code), each with screenshot UI tests.
- `App/Shared/`: Core Data + CloudKit stack, session and roles, Health sync,
  theme (iOS, macOS, watchOS). `App/SharedUI/`: SwiftUI screens, PDF export,
  email, iCloud sharing UI (iOS, macOS). `App/iOS`, `App/macOS`,
  `App/watchOS`, `App/Widgets`, `App/Messages`: entry points. The iOS stores
  live in the app group, so the iMessage app opens the same chart. `App/Resources/`: asset
  catalog and `PrivacyInfo.xcprivacy`.
- `Packages/CanaKit/`: method rules, notation and CSV. Plain Swift with unit
  tests, runs on Linux.
- `android/`: Cana for Android (Kotlin, Jetpack Compose), a preview that reads
  the same iCloud chart through CloudKit Web Services (debug builds also chart, in Development only). Its `core/` is a Kotlin
  port of CanaKit: when CanaKit's rules, notation or `DayEntry` change, port the
  change and its tests there too. Its own notes are in `android/CLAUDE.md`.
- `UITests/`: App Store screenshot tests (iPhone, iPad, Watch, Mac), driven by
  screenshot mode (`App/Shared/ScreenshotMode.swift`: in-memory demo data, no
  iCloud or Health).
- `Design/`: logo and icon sources; `scripts/render-icons.sh` renders them.
- The iMessage app's screenshots are uploaded by the shared Screenshots
  workflow (`imessage-screenshots: true`) after the regular upload, since
  deliver doesn't know their sizes.
- `scripts/setup-cloudkit-schema.sh`: creates the CloudKit schema (including
  `cloudkit.share`) in Development for deploying to Production.
- `docs/RELEASING.md`: Cana's own release setup. `README.md` is user
  documentation; `CHANGELOG.md` the release history; `PRIVACY.md` the
  privacy policy (HealthKit apps must have one).

## Identifiers

Bundle ID `com.bismanautomations.cana` (`.watchkitapp`, `.watchkitapp.widgets`
for the Watch face widgets, `.widgets` for both the iOS and Mac widgets, `.messages`), App Group
`group.com.bismanautomations.cana`, iCloud container
`iCloud.com.bismanautomations.cana`. They keep the bisman-automations prefix
from before the repo moved, and never change after the first App Store
release. The Team ID goes in the git-ignored `Configs/Local.xcconfig`
(`DEVELOPMENT_TEAM = ...`), never in `project.yml`.

## Checks

The shared checks below, plus:

```
swift test --package-path Packages/CanaKit
xcodebuild build-for-testing -project Cana.xcodeproj -scheme CanaMac \
  -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build-for-testing -project Cana.xcodeproj -scheme CanaWatch \
  -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO
```

## Conventions

- Phases, stamps and Peak are suggestions from each method's published rules,
  and the couple can always set Peak themselves. Cana is a charting tool, not a
  medical device: no contraceptive or medical claims in the UI, docs or
  listing.
- Roles: wife, husband, solo (a woman charting for herself, who can add her
  husband later) and provider. Roles are tied to iCloud accounts. The husband
  is encouraged to chart for his wife, in every method.
- Apple Health: writes only from the wife's iPhone (including days her
  husband charted). The only reads are basal and body temperature, on the
  wife's iPhone or iPad when she turns them on (`HealthReader`): the day's
  readings are listed on its entry, never stored, and only the one she picks
  becomes the day's temperature. Never store or sync other Health data, or
  readings she didn't pick.
- Sharing: the chart is shared read-write between spouses; a cycle sent to a
  provider is a frozen `CDCycleSnapshot` in its own zone, shared read-only,
  plus a PDF and CSV by email.
- Core Data entities and attributes are the CloudKit schema. Changes are
  additive; after one, run `scripts/setup-cloudkit-schema.sh` and remind
  Donavan to deploy the schema to Production before testing TestFlight.
- Screenshot UI tests name attachments `01-Today` (iOS), with `iMessage` in
  the name for the iMessage app, and `mac-01-Today` (Mac); change the demo data in `ScreenshotMode.swift`, never real data.

## Open decisions

- None.

<!-- BEGIN BisMan-Catholic shared rules -->
<!-- This block is the same in every BisMan-Catholic repo. Edit it in
     BisMan-Catholic/.github (templates/CLAUDE.shared.md) and copy it to
     every repo; the Validate workflow's "standards" job checks it matches. -->

## Shared rules (every BisMan-Catholic repo)

### Releases

- The version lives in `MARKETING_VERSION` in `project.yml`. CI sets the
  build number (`CURRENT_PROJECT_VERSION`) to the workflow run number, so
  never bump it by hand.
- Versions follow [Semantic Versioning](https://semver.org): patch for fixes,
  translations, docs and CI; minor for new features, screens, widgets or
  intents; major when something users rely on is removed or their data has to
  be migrated in a way they'll notice.
- Check what is released before choosing a version:
  `git ls-remote --tags origin | awk -F/ '{print $3}' | sort -V | tail -1`
  (`sort -V`: plain sorting puts `v1.10.0` before `v1.9.0`). Never add
  changes to a released version. If `MARKETING_VERSION` has no tag yet, add
  to its CHANGELOG section instead of bumping again.
- In the release commit, named `Release X.Y.Z`, bump `MARKETING_VERSION` and
  write the notes directly under a new `## [X.Y.Z] - YYYY-MM-DD` heading in
  `CHANGELOG.md` (Keep a Changelog: Added, Changed, Deprecated, Removed,
  Fixed, Security), with that version's link at the bottom. There is no
  `## [Unreleased]` section. The standards check fails if one is present.
- Ask Donavan before every push. Push fast-forward only: never force-push,
  rebase or amend anything already pushed, or rewrite history in any other
  way.
- Pushing to `main` runs **Draft release**, which creates or refreshes a
  draft `vX.Y.Z` whose notes are just that version's CHANGELOG section and a
  Full Changelog link. **Donavan publishes the draft himself**; publishing
  creates the tag, and the tag runs **TestFlight**. Never create or push
  tags, publish releases, edit published releases, or run **App Store
  Release**.
- TestFlight first checks that the tag matches `project.yml` and the
  CHANGELOG and is on `main`. If it fails, fix it with a new patch release,
  not by moving the tag.

### Commits

- Author commits as `Donavan Becker <donavan.becker@icloud.com>` (set
  `git config user.name` / `user.email` in the clone). Credit an AI
  assistant with a `Co-Authored-By:` trailer if you like, never as the author.
- Subject lines are plain, imperative and say what changed for the user
  ("Show what's left in each category on the widget"). No `fix:`/`feat:`
  prefixes. Release commits are "Release X.Y.Z".
- Commit and push only when asked.

### CI (shared workflows)

- `.github/workflows/` holds thin callers of the reusable workflows in
  [BisMan-Catholic/.github](https://github.com/BisMan-Catholic/.github):
  `build.yml` (each scheme for its platform, package and unit tests),
  `validate.yml` (standards), `draft-release.yml`, `testflight.yml`,
  `app-store-release.yml` and, optionally, `screenshots.yml`. Don't add
  steps or other jobs to the callers. Use the shared workflow's inputs, or
  change the shared workflow so every app gets the improvement.
- The App Store Connect API key and Team ID are organization secrets
  (`ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `APPLE_TEAM_ID`), passed with
  `secrets: inherit`. Never write them, or a `.p8` file, into the repo.
- A workflow only this repo needs (a server deploy, a data sync) starts with
  `# Repo-specific: <why>`. Everything else is a shared caller.
- TestFlight archives are signed ad hoc and signed for the App Store at
  upload, so no Apple Development certificate is made. Don't switch a repo
  to `archive-signing: automatic` without a reason.
- The apps target the newest major OS (27) only, unless this repo's notes
  above say why it supports older ones. Changing the minimum means changing
  `project.yml`, the README's badge and Requirements, and a CHANGELOG entry
  together.

### Before saying work is done

Generate the project and build every target the way CI does:

```
xcodegen
xcodebuild build-for-testing -project <App>.xcodeproj -scheme <App> \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

Also run the unit tests when the repo has them, build each other platform in
`build.yml`, and run the standards check:
`python <path to BisMan-Catholic/.github>/scripts/check_repo.py .`.
Without a Mac, say what couldn't be built.

### Code and docs

- Change `project.yml`, never a generated `.xcodeproj`, `Info.plist` or
  entitlements file. `DEVELOPMENT_TEAM` stays `YOUR_TEAM_ID` in git.
- Bundle IDs, App Group and iCloud container IDs, CloudKit record types and
  fields, App Intent identifiers and widget kinds never change after a
  release. Data model changes are migrations; when the CloudKit schema
  changes, say so in the CHANGELOG and remind Donavan to deploy it to
  Production before the TestFlight build is tested.
- Keep the privacy promise: no analytics, ads, tracking or third-party SDKs,
  and no data leaves the user's devices and iCloud except what they choose to
  share. When what the app accesses changes, update `PRIVACY.md` and
  `PrivacyInfo.xcprivacy` in the same commit.
- Never put personal details in the repo (README, CHANGELOG, code, tests,
  screenshots, demo data): no names, email addresses, Team IDs, account or
  device identifiers, or real health or financial data. Use placeholders.
- `README.md` is user documentation with the standard header (icon, name,
  promise, badges) and sections Features, Getting started, Privacy,
  Requirements, Support, Development, License. Use plain language and the
  names the app's UI uses.
<!-- END BisMan-Catholic shared rules -->

