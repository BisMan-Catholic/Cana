import XCTest

/// Shared helpers for the App Store screenshot tests. Attachment names become file
/// names (see scripts/collect_screenshots.py).
class ScreenshotTestCase: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    /// Launches the app in screenshot mode. With `reuse`, an app that is still running
    /// with the same arguments (left by `warmUp(quit: false)`) is brought to the front
    /// instead of being quit and launched again.
    @MainActor
    func launch(method: String? = nil, scene: String? = nil, reuse: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-screenshots"]
            + (method.map { ["-screenshotMethod", $0] } ?? [])
            + (scene.map { ["-screenshotScene", $0] } ?? [])
        #if os(macOS)
        // Don't restore windows from the run before. A relaunch after app.terminate()
        // can otherwise come up with no window at all.
        app.launchArguments += ["-ApplePersistenceIgnoreState", "YES"]
        #endif
        if reuse {
            let state = app.state
            if state != .notRunning, state != .unknown {
                app.activate()
            } else {
                app.launch()
            }
        } else {
            app.launch()
        }
        #if os(macOS)
        if !app.windows.firstMatch.waitForExistence(timeout: 10) {
            app.activate()
            app.typeKey("n", modifierFlags: .command) // File > New Window
            _ = app.windows.firstMatch.waitForExistence(timeout: 10)
        }
        #endif
        return app
    }

    /// Launches once without querying, for a test named `test0WarmUp` (tests run in name
    /// order). The first launch on a fresh simulator can time out, or keep the app too busy
    /// to quit, and the screenshot tests launch again anyway, so a problem here doesn't
    /// fail the run. With `quit: false` the app is left running for `launch(reuse: true)`:
    /// on the Watch simulator a quit that fails here also makes the next `launch()` fail,
    /// because `launch()` has to quit the running app first.
    @MainActor
    func warmUp(seconds: UInt32 = 20, quit: Bool = true) {
        XCTExpectFailure("The first launch on a fresh simulator can be slow", strict: false)
        let app = launch()
        // Pump the run loop instead of blocking @MainActor with sleep().
        RunLoop.current.run(until: Date().addingTimeInterval(TimeInterval(seconds)))
        if quit { app.terminate() }
    }

    /// Taps a tab, sidebar item or button with this label, whichever exists.
    @MainActor
    @discardableResult
    func tap(_ label: String, in app: XCUIApplication, timeout: TimeInterval = 5) -> Bool {
        let candidates: [XCUIElement] = [
            app.tabBars.buttons[label].firstMatch,
            app.buttons[label].firstMatch,
            app.staticTexts[label].firstMatch,
            app.cells.containing(.staticText, identifier: label).firstMatch,
        ]
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            for element in candidates where element.exists && element.isHittable {
                #if os(macOS)
                element.click()
                #else
                element.tap()
                #endif
                return true
            }
            usleep(250_000)
        } while Date() < deadline
        return false
    }

    @MainActor
    func snap(_ name: String, of app: XCUIApplication, after element: XCUIElement? = nil, window: Bool = false) {
        if let element { _ = element.waitForExistence(timeout: 8) }
        sleep(1) // let animations settle
        let screenshot = window ? app.windows.firstMatch.screenshot() : XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
