import XCTest

/// Mac App Store screenshots. Captures the app window; scripts/collect_screenshots.py
/// places each one on a 2880×1800 background, a size the Mac App Store accepts.
final class MacScreenshotTests: ScreenshotTestCase {
    @MainActor
    func testMacScreenshots() {
        let app = launch()
        let window = app.windows.firstMatch
        _ = window.waitForExistence(timeout: 10)

        snap("mac-01-Today", of: app, after: app.staticTexts["Cycle day 18"], window: true)

        tap("Chart", in: app)
        snap("mac-02-Chart", of: app, after: app.staticTexts["Summary"], window: true)

        tap("Share", in: app)
        snap("mac-03-Share", of: app, after: app.staticTexts["Your spouse"], window: true)
        app.terminate()

        let st = launch(method: "symptoThermal")
        tap("Chart", in: st)
        snap("mac-04-SymptoThermal", of: st, after: st.staticTexts["Summary"], window: true)
        st.terminate()
    }
}
