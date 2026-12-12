import XCTest

/// iPhone and iPad App Store screenshots. Run by the TestFlight workflow on the newest
/// iPhone Pro Max and 13-inch iPad Pro simulators.
final class ScreenshotTests: ScreenshotTestCase {
    /// Runs first (tests run in name order). The first launch on a fresh simulator can
    /// keep the app too busy to answer UI queries, so launch once without querying.
    @MainActor
    func test0WarmUp() {
        let app = launch()
        sleep(20)
        app.terminate()
    }

    @MainActor
    func testAppScreenshots() {
        let app = launch()

        snap("01-Today", of: app, after: app.staticTexts["Cycle day 18"])

        tap("Chart", in: app)
        snap("02-Chart", of: app, after: app.staticTexts["Summary"])

        tap("Cycles", in: app)
        snap("03-Cycles", of: app, after: app.navigationBars["Cycles"])

        tap("Share", in: app)
        snap("04-Share", of: app, after: app.staticTexts["Your spouse"])

        tap("Today", in: app)
        if tap("Edit today", in: app) {
            snap("05-LogDay", of: app, after: app.navigationBars.firstMatch)
        }
        app.terminate()
    }

    @MainActor
    func testTemperatureChart() {
        let app = launch(method: "symptoThermal")
        tap("Chart", in: app)
        snap("06-SymptoThermal", of: app, after: app.staticTexts["Summary"])
        app.terminate()
    }

    /// iMessage app screenshots ("iMessage" in the name sends them to the iMessage section).
    @MainActor
    func testMessagesScreenshots() {
        let compact = launch(scene: "messages-compact")
        snap("iMessage-01-SendCycle", of: compact, after: compact.buttons["Send This Cycle"])
        compact.terminate()

        let expanded = launch(scene: "messages-expanded")
        snap("iMessage-02-ChooseCycle", of: expanded, after: expanded.buttons["Send"])
        expanded.terminate()

        let charting = launch(scene: "messages-chart")
        snap("iMessage-03-ChartToday", of: charting, after: charting.buttons["Save"])
        charting.terminate()
    }
}
