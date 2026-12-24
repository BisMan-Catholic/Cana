<p align="center"><img src="Design/cana-mark.png" width="140" alt="Cana logo"></p>

<h1 align="center">Cana</h1>

<p align="center"><b>Natural Family Planning charting for couples, on iPhone, iPad, Mac and Apple Watch.</b></p>

<p align="center">
  <a href="https://github.com/BisMan-Catholic/Cana/actions/workflows/build.yml"><img src="https://github.com/BisMan-Catholic/Cana/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  <a href="https://github.com/BisMan-Catholic/Cana/actions/workflows/validate.yml"><img src="https://github.com/BisMan-Catholic/Cana/actions/workflows/validate.yml/badge.svg" alt="Validate"></a>
  <img src="https://img.shields.io/badge/iOS%20%C2%B7%20macOS%20%C2%B7%20watchOS-27%2B-blue" alt="iOS, macOS and watchOS 27+">
  <img src="https://img.shields.io/badge/price-free-brightgreen" alt="Free">
  <img src="https://img.shields.io/badge/data%20collected-none-brightgreen" alt="Data Not Collected">
</p>

---

Cana supports six methods, each charted in its own notation:

| Method | Signs | Chart |
| --- | --- | --- |
| Creighton Model | Cervical mucus (standardized codes like `10KL x3`) | Red, green, white-baby, green-baby, yellow and yellow-baby stamps; Peak and 1-2-3 count |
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
- **Name your chart.** A chart is called after the wife ("Mary's chart") until you give it a name of your own in **Settings › Chart**. The name syncs to your spouse and is used in Settings, on PDFs and iCloud invitations, and in the iMessage app.
- **Manage charts.** Started your own chart before tapping the link your spouse sent? Cana offers to merge it into the shared one. In **Settings › Manage Charts** you can also rename a chart, merge any chart into another or delete one. A day both charts have keeps every sign either of you recorded; where both recorded the same sign, the reading saved last is kept.
- **Charted like paper.** Each day is a tall stamp with rounded corners, with the code, temperature and tests under it and an **I** for intercourse. A positive pregnancy test ends the cycle on that day, and the chart shows the pregnancy instead of months of blank days until the next cycle.
- **Predictable Peak Day.** Off unless you turn it on in **Settings › Chart**. Then **This cycle** on Today says whether Peak may be coming soon. It looks at the signs your method itself watches as Peak gets closer, from the last three days (peak-type or most fertile mucus, a High monitor reading, a positive LH test, cervix changes, a temperature rise), and at the cycle days of your last six Peaks. It's an estimate, not one of the method's rules: Peak is only known once it has passed. The setting is part of the chart, so it's on for both of you, and the Watch and Android show it too.
- **iCloud Sync.** **Settings › iCloud Sync** shows whether iCloud is signed in and when your chart last set up, sent and received changes. **Sync Now** sends anything still waiting on this device and shows what iCloud reports. If syncing or sharing fails, it shows what iCloud reported; a screenshot of it helps when asking for support.
- **Tab order.** Drag the tabs into the order you want in **Settings › Tab Order** on iPhone and iPad. On the Mac, drag the items in the sidebar, and right-click one for **Reset Sidebar Order**. Cana opens on the first one, and each device keeps its own order.
- **About Cana.** **Settings › About Cana** has the version, links to report a problem or suggest an idea, and the privacy policy.
- **Apple Health, wife's iPhone only.** Period, cervical mucus, basal temperature, ovulation and progesterone tests and intercourse are written to Health only from the wife's iPhone, including days her husband charted. The husband's devices never write, so his Health app never records a cycle. Every sample carries a sync identifier, so editing a day replaces it rather than duplicating it.
- **Temperatures from Apple Health.** If your thermometer or its app saves to Health, turn on **Settings › Apple Health › Show temperatures from Apple Health** on the wife's iPhone or iPad. Each day's entry then lists that day's readings, the first basal temperature of the morning first, and tapping one fills in the temperature and the time it was taken. Only the reading you pick is saved, as part of your chart, and Cana doesn't save it back to Health a second time. Temperatures Cana saved itself, and Apple Watch's wrist temperature, aren't listed.
- **Providers.** Save each provider's name and email. Sending a cycle builds a PDF of the chart and opens an email to them with the PDF and CSV attached. Providers who use Cana can also get a read-only iCloud copy of just that cycle.
- **Import / export.** Cana CSV and PDF files import exactly (the PDF carries its data inside). CSVs from other apps are matched by column names like Flow, BBT, CM, OPK. Chart PDFs exported from the FertilityCare App import with each day's bleeding, Creighton code, intercourse and marked Peak, one cycle per row (Cana works out its own stamps). Other apps' PDFs are read best-effort, with a preview before importing.
- **Apple Watch:** today's status and quick logging. **Widgets:** in every size. Small shows the cycle day and today's stamp, medium adds the last week, large and extra large (iPad) show the cycle so far with each day's code, the tall extra large size adds when the cycle started and its Peak, and the Lock Screen widgets show the cycle day. While today isn't charted, today's stamp shows a plus that opens today's entry. The Mac app has its own desktop and Notification Center widgets in the same sizes (Lock Screen ones aside), so they don't need your iPhone. On Apple Watch, Watch face widgets show the cycle day and today's stamp in a corner, circular or rectangular spot and in the Smart Stack, and the cycle day and phase in the line at the top of the face. Hidden when the device is locked. **Chart Today control:** add it to Control Center or the Lock Screen, or set it as the Action button's control (or put it in the Mac's Control Center or menu bar), and one tap opens today's entry.
- **iMessage app:** chart the day right in Messages, and your spouse gets a bubble with what was observed. You can also send the current cycle, or any past one, as a chart bubble with the cycle's PDF attached. A spouse who taps a bubble sees that day or cycle from the shared chart. Days charted in Messages on the wife's iPhone are saved to Apple Health the next time Cana opens or refreshes in the background.

## Getting started

1. Open Cana and say who you are: **I'm the wife**, **I'm the husband**, **I'm charting for myself** (for your own health, without a linked husband for now) or **I'm a provider or instructor**.
2. Pick the method you were taught. Each one charts in its own notation.
3. To chart together, invite your spouse from **Share**. They join with their own iCloud account.
4. Turn on Apple Health on the wife's iPhone if you'd like the chart saved there, and the daily reminder if you'd like one.

Already charting in another app? Import its CSV (or PDF) export, and check the preview before importing.

## Privacy

Cana doesn't collect anything. Your chart lives on your devices and in your iCloud account, and in your spouse's and any provider's only if you share it with them. The developer can't see it. Cana writes to Apple Health from the wife's iPhone, and reads only temperatures, only if she turns that on, so she can pick one for the chart. There are no analytics, ads or third-party SDKs. Read the full [privacy policy](PRIVACY.md).

## Requirements

- iPhone or iPad with iOS or iPadOS 27 or later
- Mac with macOS 27 or later (optional)
- Apple Watch with watchOS 27 or later (optional)
- iCloud turned on, for sync and sharing

## Support

Found a bug or have an idea? [Open an issue](https://github.com/BisMan-Catholic/Cana/issues). Please don't attach your real chart; use made-up observations.

---

## Development

### Project layout

```
App/
  Shared/       Core Data + CloudKit stack, session/roles, Health sync, theme   (iOS, macOS, watchOS)
  SharedUI/     SwiftUI screens, PDF export, email, iCloud sharing UI          (iOS, macOS)
  iOS/ macOS/ watchOS/ Widgets/ Messages/   app entry points (Widgets/ builds the iPhone, Mac and Watch face widgets)
  Resources/    asset catalog (icons, logo), privacy manifest
Packages/CanaKit/   method rules, notation, CSV — plain Swift with unit tests
android/            Cana for Android (preview): reads the same iCloud chart
UITests/            App Store screenshot tests (iPhone, iPad, Watch, Mac)
fastlane/           TestFlight → App Store submission and screenshot upload
Design/             logo source (SVG) — scripts/render-icons.sh renders the icons
project.yml         XcodeGen project spec
```

### Building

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

#### One-time Apple Developer setup

1. Register the App IDs the project uses (see `project.yml`): the app, the `.watchkitapp`, the `.widgets` extension (used by both the iPhone and Mac widgets), the `.watchkitapp.widgets` Watch face widgets and the `.messages` iMessage app.
2. Create the iCloud container `iCloud.<bundle id>` and the app group `group.<bundle id>`, and enable iCloud (CloudKit), Push Notifications, HealthKit and App Groups on the App IDs.
3. Create the CloudKit schema with `scripts/setup-cloudkit-schema.sh`, then deploy it to Production. See [docs/RELEASING.md](docs/RELEASING.md).

### Releasing

Each version is built on its own release branch, such as `release/1.2`. To send a new build to TestFlight, run the **TestFlight** workflow by hand on that branch; it uploads the iOS (with Watch) and Mac builds and refreshes the App Store screenshots. When the version is ready, the release branch is merged into `main` and the GitHub release `vX.Y.Z` is published, which builds the release from `main`. The **App Store Release** workflow submits a build for review. The workflows are the shared ones in [BisMan-Catholic/.github](https://github.com/BisMan-Catholic/.github), whose README covers the release steps and setup; Cana's own setup (identifiers, the CloudKit schema, screenshots, review notes) is in [docs/RELEASING.md](docs/RELEASING.md).

### Tests

```sh
swift test --package-path Packages/CanaKit
```

CI (**Build**) runs the rules tests on Linux and macOS, and builds all three apps and their screenshot UI tests.

### Android

`android/` holds a preview of Cana for Android. It signs in to iCloud with the person's Apple Account through CloudKit Web Services and shows the same chart, with a Kotlin port of CanaKit's rules. It reads the chart; debug builds can also chart days, in iCloud's Development environment only, until writes are checked against the Apple app. Setup and how it works are in [android/README.md](android/README.md).

### Data model

| Entity | What it holds | Where |
| --- | --- | --- |
| `CDChart` | Name, method, options, units, people's names, and which iCloud account is the wife's and the husband's | Owner's private store; shared read-write with the spouse |
| `CDDay` | One day's `DayEntry` as JSON | Under the chart |
| `CDCycle` | A cycle's first day | Under the chart |
| `CDProvider` | Provider name, email, practice | Under the chart |
| `CDCycleSnapshot` | A frozen copy of one cycle (CSV + PDF) sent to a provider | Its own zone; shared read-only |

## License

© 2026 BisMan Catholic. All rights reserved.
