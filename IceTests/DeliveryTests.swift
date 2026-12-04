import XCTest

final class DeliveryTests: XCTestCase {
  func testDeliveryAndBook() {
    let app = XCUIApplication()
    app.launchEnvironment["ARCADE_SILENT_QA"] = "1"
    app.launchEnvironment["QA_RECORD_SUITE"] = "ice.qa." + UUID().uuidString
    app.launch()
    let image = XCTAttachment(screenshot: app.screenshot())
    image.name = "Beht Cleic sheet"
    image.lifetime = .keepAlways
    add(image)
    app.buttons["deliver"].tap()
    XCTAssertTrue(app.buttons["Next end"].waitForExistence(timeout: 10))
    app.buttons["Throw again"].tap()
    XCTAssertTrue(app.buttons["deliver"].exists)
    app.buttons["deliver"].tap()
    XCTAssertTrue(app.buttons["Next end"].waitForExistence(timeout: 10))
    app.buttons["Next end"].tap()
    XCTAssertTrue(app.staticTexts["Thread the port"].exists)
    app.buttons["Club book"].tap()
    app.buttons["iceDaily"].tap()
    XCTAssertTrue(app.buttons["deliver"].exists)
  }
}
