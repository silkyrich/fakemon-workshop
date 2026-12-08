import XCTest

final class FakemonWorkshopUITests: XCTestCase {
    func testBuildAndSaveOnIPad() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Design bench"].waitForExistence(timeout: 10))
        app.buttons["Storm"].tap()
        app.buttons["Save to Dex"].tap()
        app.buttons["My Dex"].tap()
        XCTAssertTrue(app.staticTexts["My Dex"].waitForExistence(timeout: 6))
        let edit = app.buttons["Edit"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        edit.tap()
        XCTAssertTrue(app.staticTexts["Design bench"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["Storm"].isSelected)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Fakemon Workshop on iPad"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
