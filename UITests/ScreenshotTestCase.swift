import XCTest

/// Shared helpers for the App Store screenshot tests. Attachment names become file
/// names (see scripts/collect_screenshots.py).
class ScreenshotTestCase: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    func launch(method: String? = nil, scene: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-screenshots"]
            + (method.map { ["-screenshotMethod", $0] } ?? [])
            + (scene.map { ["-screenshotScene", $0] } ?? [])
        app.launch()
        return app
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
