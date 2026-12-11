import XCTest

/// iPhone and iPad App Store screenshots. Run by the TestFlight workflow on the newest
/// iPhone Pro, iPhone Pro Max and 13-inch iPad Pro simulators.
final class ScreenshotTests: ScreenshotTestCase {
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
}
