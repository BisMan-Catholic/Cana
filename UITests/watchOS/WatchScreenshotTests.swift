import XCTest

/// Apple Watch App Store screenshots.
final class WatchScreenshotTests: ScreenshotTestCase {
    /// Runs first (tests run in name order). The first launch on a freshly booted Watch
    /// simulator can time out. See `warmUp()`.
    @MainActor
    func test0WarmUp() {
        warmUp(seconds: 30)
    }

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
