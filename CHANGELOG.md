# Changelog

All notable changes to Cana are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [1.2.0] - 2026-12-25

### Added
- A Time Sensitive setting for the daily reminder in Settings › Reminders. It lets the reminder through Focus and keeps it on the Lock Screen longer, and still stays quiet in silent mode
- Ring as an alarm, an optional setting for the daily reminder on iPhone and iPad. It's off unless you turn it on. Cana then rings a real alarm at your reminder time, through silent mode and Focus, with a Chart now button that opens today's entry. It skips days that are already charted, like the reminder, and shows on a paired Apple Watch too. Cana asks for permission to set alarms the first time you turn it on
- A Sync Now button and the time Cana last synced in Settings › iCloud Sync on iPhone, iPad and Mac. Sync Now sends anything still waiting on this device and shows what iCloud reports. Cana still syncs on its own, so you only need it to check
- Choose the order of the tabs. On iPhone and iPad, drag Today, Chart, Cycles, Share and Settings into the order you want in Settings › Tab Order. On the Mac, drag them in the sidebar itself, and right-click one for Reset Sidebar Order. Cana opens on the first one, and each device keeps its own order
- Predictable Peak Day, off unless you turn it on in Settings › Chart. This cycle on Today then says whether Peak may be coming soon, from the signs your method watches as Peak gets closer (like peak-type mucus, a High monitor reading or a positive LH test) and the days your last six Peaks came. It's an estimate, not one of the method's rules, and it shows on Apple Watch and Android too

### Security
- Chart PDFs, CSVs and email attachments you share or save are deleted once the share sheet or save panel closes, and any left behind are cleared the next time Cana opens. On iPhone and iPad they're also protected while the device is locked
- A shared cycle's title can no longer put its exported PDF outside Cana's export folder. Slashes, hidden characters and leading dots are taken out of titles before they name a file

## [1.1.0] - 2026-12-19

### Added
- Import chart PDFs exported from the FertilityCare App in Settings › Import CSV or PDF. Each day's bleeding, Creighton code, intercourse and marked Peak come across, with each row of the chart as a cycle. The stamps in those PDFs are pictures, so Cana works out its own from the codes. Check the preview before importing. If Cana can't make out a chart's layout, it says so and imports nothing
- Settings › iCloud Sync shows whether iCloud is signed in and the latest setup, import and export result for your own chart and the one shared with you, with what iCloud reported if something failed
- Settings › About Cana shows the version and build, this device's iCloud and system, and links to the guide, what's new, reporting a problem, rating Cana, telling a friend, the privacy policy and the source code
- Mark a pregnancy test in Log Day. A positive test ends the cycle on that day, and the chart and Cycles show "Positive pregnancy test" with how long until the next cycle, instead of months of blank days
- The Marquette monitor reading (L, H or P) shows on each day's stamp
- Medium, large and extra large (iPad) widgets: medium shows today and the last week, large and extra large show the cycle so far with each day's stamp, code and intercourse
- A tall extra large widget, a full Home Screen page on iPhone: the cycle so far with each day's stamp, code and intercourse, plus when the cycle started and its Peak
- A plus on the widgets' today stamp while today isn't charted. Tap it to open today's entry in Cana. In medium and larger widgets, tapping today's stamp opens today's entry even once it's charted
- Temperatures from Apple Health. Turn on Settings › Apple Health › Show temperatures from Apple Health on the wife's iPhone or iPad, and each day's entry lists the temperatures your thermometer or its app saved to Health that day, the first basal temperature of the morning first. Tap one to fill in the temperature and the time. Only the reading you pick is saved, and Cana doesn't save it back to Health a second time
- A Chart Today control that opens today's entry in one tap. Add it to Control Center or the Lock Screen, or set it as the Action button's control, on iPhone and iPad, or add it to Control Center or the menu bar on the Mac. People who can only view the chart just get Cana opened
- Widgets on the Mac, from the Mac app itself: small, medium, large, extra large and tall, for the desktop and Notification Center. Adding a Cana widget on the Mac no longer goes through iPhone Mirroring, and the plus on today's stamp opens today's entry in the Mac app
- Watch face widgets on Apple Watch: the cycle day and today's stamp in the corner, circular and rectangular spots and the Smart Stack, and the cycle day and phase in the line at the top of the face. The Watch app keeps them up to date. On faces that tint everything one color, the stamp takes the face's color, and the rectangular and top-line widgets still say the phase in words

### Changed
- Each day's stamp is a tall card with rounded corners, like the stickers on a paper chart, for every method
- Creighton and Billings baby stamps show an outlined baby instead of a stick figure, and the legend lists white, green and yellow baby stamps
- Intercourse is charted with an I, as on a paper chart, instead of a heart
- A cycle followed by more than 40 days without charting ends at its last charted day with a "Not charted" note, and isn't counted in the cycle lengths the rules use. Imported charts with a long break, such as during a pregnancy, no longer show one very long cycle
- CSV exports have a pregnancy_test column
- The privacy policy and support links moved from Settings into About Cana
- Replace in Import now also replaces the cycle starts already charted within the file's dates, so importing a chart again clears out starts it doesn't have
- The daily reminder stays quiet on days that are already charted, by either spouse. It still comes on days that aren't, at the time set in Settings › Reminders

### Fixed
- Cycles longer than about 33 days no longer push their row past the edges of the Cycles list, cutting off the date and Peak day. Each row's stamps shrink just enough to fit
- iCloud sync and sharing on iOS 26 and later: CloudKit rejected uploads with "To use one time links, you must have the 'com.apple.developer.icloud-extended-share-access' entitlement", so changes on one device didn't reach the other. Settings › iCloud Sync showed it as a failed Private Export

## [1.0.0] - 2026-12-12

The first App Store release.

### Added
- Give each chart its own name in Settings › Chart, or with Rename in Manage Charts. Leave it blank to go back to the default title. The name syncs to both spouses and appears in the chart list, PDFs, iCloud invitations and the iMessage app. This adds a field to the iCloud schema, so the schema has to be deployed to Production before this build is tested
- Settings links to the privacy policy and to support

### Changed
- The Apple Health permission text lists everything Cana saves to Health, and says Cana never reads from it

## [0.2.0] - 2026-12-12

### Added
- Manage Charts in Settings: switch charts, merge one chart into another, or delete a chart (or leave one shared with you). Merging moves every day, cycle start and provider over. A day both charts have keeps every sign either chart recorded, and where both recorded the same sign, the reading saved last is kept
- If you started your own chart and then joined the one your spouse shared, Cana offers to merge yours into the shared chart

## [0.1.0] - 2026-12-11

### Added
- Chart the day from the iMessage app: tap Chart Today, record the observations, and send your spouse a bubble with what was charted. Tapping a day bubble shows that day from your shared chart, ready to edit

## [0.0.2] - 2026-12-11

The first TestFlight build. Version 0.0.1 didn't reach TestFlight.

### Fixed
- The iPhone, iPad, Apple Watch and Mac apps now build for TestFlight and the App Store

## [0.0.1] - 2026-12-11

First TestFlight build.

### Added
- Charting for six natural family planning methods, each in its own notation:
  - **Creighton Model:** standardized codes like `10KL x3`, plus stamps
  - **Billings Ovulation Method:** sensations and the Basic Infertile Pattern
  - **Couple to Couple League:** sympto-thermal rules
  - **Sympto-Thermal:** Sensiplan-style double-check
  - **Marquette Method:** monitor, with optional mucus
  - **Boston Cross Check**
- Peak day, count of three, temperature shift and fertile-phase suggestions from each method's published rules, with a manual Peak override
- Temperature chart with coverline. Optional signs: LH and PdG strips, hormone levels (Mira, Inito, Proov), cervix
- iCloud sync across iPhone, iPad, Mac and Apple Watch
- Couple sharing: wife and husband each use their own iCloud account, and roles are tied to the account. The husband is encouraged to chart, with his own daily reminder
- Apple Health: the wife's iPhone saves period, cervical mucus, basal temperature, ovulation and progesterone tests and intercourse. Nothing is written from the husband's devices
- Providers: save a name and email, then send a cycle as a PDF by email, with an optional read-only iCloud copy
- Import Cana CSV/PDF files exactly, and CSVs from other apps. Export the chart as CSV and any cycle as PDF
- Apple Watch app for today's status and quick logging
- Home Screen and Lock Screen widgets, hidden while the device is locked
- iMessage app: send the current cycle, or any past one, as a chart bubble with the cycle's PDF attached. Your spouse can tap the bubble to see that cycle in your shared chart

[1.2.0]: https://github.com/BisMan-Catholic/Cana/releases/tag/v1.2.0
[1.1.0]: https://github.com/BisMan-Catholic/Cana/releases/tag/v1.1.0
[1.0.0]: https://github.com/BisMan-Catholic/Cana/releases/tag/v1.0.0
[0.2.0]: https://github.com/BisMan-Catholic/Cana/releases/tag/v0.2.0
[0.1.0]: https://github.com/BisMan-Catholic/Cana/releases/tag/v0.1.0
[0.0.2]: https://github.com/BisMan-Catholic/Cana/releases/tag/v0.0.2
[0.0.1]: https://github.com/BisMan-Catholic/Cana/releases/tag/v0.0.1
