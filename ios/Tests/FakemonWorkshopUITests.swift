import XCTest

final class FakemonWorkshopUITests: XCTestCase {
    func testBuildAndSaveOnIPad() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Form"].waitForExistence(timeout: 10))
        app.buttons["Storm"].tap()
        app.buttons["Save to Dex"].tap()
        app.buttons["My Dex"].tap()
        XCTAssertTrue(app.staticTexts["My Dex"].waitForExistence(timeout: 6))
        let edit = app.buttons["Edit"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        edit.tap()
        XCTAssertTrue(app.staticTexts["Form"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["Storm"].isSelected)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Fakemon Workshop on iPad"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testSketchCanBecomeAnIllustrationReference() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["My Dex"].waitForExistence(timeout: 10))
        app.buttons["My Dex"].tap()
        app.buttons["New creature"].tap()
        app.buttons["Draw"].tap()

        let canvas = app.descendants(matching: .any)["drawing-surface"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 6))
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.35))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.6))
        start.press(forDuration: 0.1, thenDragTo: end)

        XCTAssertTrue(app.buttons["Illustrate my sketch"].isEnabled)
        app.buttons["Illustrate my sketch"].tap()
        XCTAssertTrue(app.buttons["Make illustration"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["Sketch"].isSelected)
        app.buttons["Draw"].tap()
        XCTAssertTrue(app.buttons["Undo stroke"].isEnabled)
    }
}
