<p align="center"><img src="Design/cana-mark.png" width="140" alt="Cana logo"></p>

# Cana

Natural Family Planning charting for couples, on iPhone, iPad, Mac and Apple Watch.

Cana supports six methods, each charted in its own notation:

| Method | Signs | Chart |
| --- | --- | --- |
| Creighton Model | Cervical mucus (standardized codes like `10KL x3`) | Red, green, white-baby, green-baby and yellow stamps; Peak and 1-2-3 count |
| Billings Ovulation Method | Mucus sensation | Stamps, Basic Infertile Pattern, Peak |
| Couple to Couple League | Mucus + basal temperature (+ cervix) | CCL sympto-thermal rules, Day 5 / Doering rule |
| Sympto-Thermal | Mucus + basal temperature (+ cervix) | Sensiplan-style double-check, minus-8 rule |
| Marquette Method | Fertility monitor (+ optional mucus) | Day 6 / earliest-Peak-minus-6 start, Peak + 3 |
| Boston Cross Check | Mucus + temperature + hormone tests | All signs cross-checked |

Phases, stamps and Peak are **suggestions** from each method's published rules. The couple or their instructor can mark the Peak themselves at any time. Cana is a charting tool, not a medical device.

## Features

- **iCloud sync** across all of a couple's devices.
- **Couple sharing.** The wife and husband each use their own iCloud account and share one chart read-write. Husbands are encouraged to chart from their wife's observations, and get their own daily reminder to ask her.
- **Roles tied to iCloud accounts.** The chart records which iCloud account is the wife's and which is the husband's.
- **Apple Health, wife's iPhone only.** Period, cervical mucus, basal temperature, ovulation and progesterone tests and intercourse are written to Health only from the wife's iPhone, including days her husband charted. The husband's devices never write, so his Health app never records a cycle. Every sample carries a sync identifier, so editing a day replaces it rather than duplicating it. Cana never reads from Health: App Store rules don't allow HealthKit data to be stored in iCloud.
- **Providers.** Save each provider's name and email. Sending a cycle builds a PDF of the chart and opens an email to them with the PDF and CSV attached. Providers who use Cana can also get a read-only iCloud copy of just that cycle.
- **Import / export.** Cana CSV and PDF files import exactly (the PDF carries its data inside). CSVs from other apps are matched by column names like Flow, BBT, CM, OPK. Other apps' PDFs are read best-effort, with a preview before importing.
- **Apple Watch:** today's status and quick logging. **Widgets:** cycle day and stamp on the Home Screen and Lock Screen, hidden when the device is locked.

## Project layout

```
App/
  Shared/       Core Data + CloudKit stack, session/roles, Health sync, theme   (iOS, macOS, watchOS)
  SharedUI/     SwiftUI screens, PDF export, email, iCloud sharing UI          (iOS, macOS)
  iOS/ macOS/ watchOS/ Widgets/   app entry points
  Resources/    asset catalog (icons, logo), privacy manifest
Packages/CanaKit/   method rules, notation, CSV — plain Swift with unit tests
UITests/            App Store screenshot tests (iPhone, iPad, Watch, Mac)
fastlane/           TestFlight → App Store submission and screenshot upload
Design/             logo source (SVG) — scripts/render-icons.sh renders the icons
project.yml         XcodeGen project spec
```

## Building

Requires Xcode 27 (iOS 27, iPadOS 27, macOS 27, watchOS 27).

```sh
brew install xcodegen
xcodegen                       # generates Cana.xcodeproj
open Cana.xcodeproj
```

Create `Configs/Local.xcconfig` (it's git-ignored) with your team:

```
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

### One-time Apple Developer setup

1. Register the App IDs the project uses (see `project.yml`): the app, the `.watchkitapp` and the `.widgets` extension.
2. Create the iCloud container `iCloud.<bundle id>` and the app group `group.<bundle id>`, and enable iCloud (CloudKit), Push Notifications, HealthKit and App Groups on the App IDs.
3. Create the CloudKit schema with `scripts/setup-cloudkit-schema.sh`, then deploy it to Production. See [docs/RELEASING.md](docs/RELEASING.md).

## Releasing

Publishing a GitHub release `vX.Y.Z` uploads the iOS (with Watch) and Mac builds to TestFlight and refreshes the App Store screenshots. The **App Store Release** workflow submits a build for review. Setup and steps are in [docs/RELEASING.md](docs/RELEASING.md). The privacy policy is in [PRIVACY.md](PRIVACY.md).

### Tests

```sh
swift test --package-path Packages/CanaKit
```

CI runs the rules tests on Linux and macOS, and builds all three apps and their screenshot UI tests.

## Data model

| Entity | What it holds | Where |
| --- | --- | --- |
| `CDChart` | Method, options, units, names, and which iCloud account is the wife's and the husband's | Owner's private store; shared read-write with the spouse |
| `CDDay` | One day's `DayEntry` as JSON | Under the chart |
| `CDCycle` | A cycle's first day | Under the chart |
| `CDProvider` | Provider name, email, practice | Under the chart |
| `CDCycleSnapshot` | A frozen copy of one cycle (CSV + PDF) sent to a provider | Its own zone; shared read-only |
