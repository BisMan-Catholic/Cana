import XCTest

/// Apple Watch App Store screenshots.
final class WatchScreenshotTests: ScreenshotTestCase {
    @MainActor
    func testWatchScreenshots() {
        let app = launch()
        snap("watch-01-Today", of: app, after: app.staticTexts["Day 18"])
        if tap("Edit today", in: app) {
            snap("watch-02-Log", of: app, after: app.staticTexts["Bleeding"])
        }
        app.terminate()
    }
}
