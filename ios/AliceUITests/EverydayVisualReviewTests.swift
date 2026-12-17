import XCTest

@MainActor
final class EverydayVisualReviewTests: XCTestCase {
    func testEverydayScreensInLightMode() { review(theme: "light", large: false) }
    func testEverydayScreensInDarkModeWithLargeText() { review(theme: "dark", large: true) }

    private func review(theme: String, large: Bool) {
        let app = XCUIApplication()
        app.launchArguments += ["-visualReview", "-alice.theme", theme]
        if large {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        XCTAssertTrue(app.buttons["chat.leading"].waitForExistence(timeout: 20))
        capture(app, "populated-chat-\(theme)")
        let composer = app.descendants(matching: .any)["composer.text"]
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.tap()
        composer.typeText("Una idea pendiente")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let send = app.buttons["composer.action"]
        XCTAssertTrue(send.isHittable, "Send must remain reachable above the keyboard")
        XCTAssertLessThanOrEqual(send.frame.maxY, app.keyboards.firstMatch.frame.minY + 1)
        capture(app, "keyboard-\(theme)")
        app.buttons["chat.leading"].tap()
        XCTAssertTrue(app.buttons["sidebar.row.Agents"].waitForExistence(timeout: 10))
        capture(app, "recents-\(theme)")
        app.buttons["sidebar.row.Agents"].tap()
        XCTAssertTrue(app.buttons["bots.back"].waitForExistence(timeout: 10))
        capture(app, "agents-\(theme)")
        app.buttons["bots.back"].tap()
        app.buttons["chat.leading"].tap()
        // Notes live in the Library, as its third part.
        app.buttons["sidebar.row.Library"].tap()
        let notesPart = app.segmentedControls["library.part"].buttons["Notes"]
        XCTAssertTrue(notesPart.waitForExistence(timeout: 10))
        notesPart.tap()
        XCTAssertTrue(app.staticTexts["Quick Notes"].waitForExistence(timeout: 10))
        capture(app, "notes-folders-\(theme)")
        app.staticTexts["Quick Notes"].tap()
        XCTAssertTrue(app.navigationBars["Quick Notes"].waitForExistence(timeout: 5))
        capture(app, "populated-notes-\(theme)")
        app.navigationBars["Quick Notes"].buttons.firstMatch.tap()
        app.navigationBars["Library"].buttons["Back"].tap()
        // The Library opens over the drawer, so closing it leaves the drawer
        // open: the leading button would close it again.
        let settings = app.buttons["sidebar.settings"]
        // The drawer lies under the conversation, so its buttons read as
        // hittable even when covered; whether the conversation has slid
        // aside (its leading button with it) is what says the drawer is open.
        XCTAssertTrue(app.navigationBars["Library"].waitForNonExistence(timeout: 5))
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        if app.buttons["chat.leading"].frame.minX < 100 { app.buttons["chat.leading"].tap() }
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        app.buttons["sidebar.settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        capture(app, "settings-\(theme)")
        // Routines left the drawer for Settings › Alice, beside Activity.
        // At the largest text sizes the row starts below the fold, and a
        // lazy list has not made it yet.
        let routines = app.buttons["settings.routines"]
        for _ in 0..<6 where !routines.exists { app.swipeUp() }
        routines.tap()
        XCTAssertTrue(app.navigationBars["Routines"].waitForExistence(timeout: 10))
        capture(app, "routines-unconnected-\(theme)")
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "alice-review-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
