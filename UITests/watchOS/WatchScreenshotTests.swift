import XCTest

/// Apple Watch App Store screenshots.
final class WatchScreenshotTests: ScreenshotTestCase {
    /// Runs first (tests run in name order). The first launch on a freshly booted Watch
    /// simulator can time out. See `warmUp()`. The app stays running, because quitting it
    /// can fail on the Watch simulator and then the screenshot test can't launch it.
    @MainActor
    func test0WarmUp() {
        warmUp(seconds: 30, quit: false)
    }

    /// Uses the app the warm-up left running, and leaves it running at the end, since
    /// no test comes after it.
    @MainActor
    func testWatchScreenshots() {
        let app = launch(reuse: true)
        snap("watch-01-Today", of: app, after: app.staticTexts["Day 18"])
        if tap("Edit today", in: app) {
            snap("watch-02-Log", of: app, after: app.staticTexts["Bleeding"])
        }
    }
}
