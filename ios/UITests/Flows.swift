import XCTest

@MainActor final class Flows: XCTestCase {
  let app = XCUIApplication()
  func launch(_ page: String = "") {
    app.launchArguments = [
      "-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-perceptaUITest", page,
    ]
    app.launch()
  }
  func shot(_ name: String) {
    Thread.sleep(forTimeInterval: 1)
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
  func tap(_ text: String) {
    let button = app.buttons.matching(
      NSPredicate(format: "label CONTAINS[c] %@ OR identifier == %@", text, text)
    ).firstMatch
    guard button.waitForExistence(timeout: 4) else {
      XCTFail("Fehlt: \(text)")
      return
    }
    button.tap()
  }
  func testLargeText() {
    app.launchArguments = [
      "-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-perceptaUITest", "large",
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
    ]
    app.launch()
    XCTAssertTrue(app.buttons["Stimme und Anzeige"].waitForExistence(timeout: 4))
    shot("Große Schrift")
    tap("Unterwegs")
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 4))
    shot("Reise mit großer Schrift")
  }
  func testTrip() {
    launch()
    shot("Start")
    tap("Unterwegs")
    let field = app.textFields.firstMatch
    guard field.waitForExistence(timeout: 4) else {
      XCTFail(app.debugDescription)
      return
    }
    field.tap()
    field.typeText("Markt Nord")
    tap("Reise speichern")
    XCTAssertTrue(app.staticTexts["Markt Nord"].waitForExistence(timeout: 4))
    shot("Reise")
    tap("Pause")
    tap("Fortsetzen")
    app.swipeUp()
    tap("Reise beenden")
    app.alerts.buttons["Beenden"].tap()
    XCTAssertTrue(field.waitForExistence(timeout: 4))
  }
  func testList() {
    launch()
    tap("Alltag")
    shot("Alltag")
    tap("Einkaufsliste")
    let field = app.textFields.firstMatch
    guard field.waitForExistence(timeout: 4) else {
      XCTFail(app.debugDescription)
      return
    }
    field.tap()
    field.typeText("Brot, Milch")
    tap("Hinzufügen")
    tap("Brot")
    shot("Liste")
    tap("Letzte Änderung")
    XCTAssertTrue(app.buttons["Milch"].exists)
  }
  func testReader() {
    launch()
    tap("Vorlesen")
    tap("Beispielkarte")
    XCTAssertTrue(app.buttons["Alles vorlesen"].waitForExistence(timeout: 16))
    shot("Vorlesen")
    tap("Bild und Ergebnis")
    XCTAssertTrue(app.buttons["Beispielkarte lesen"].waitForExistence(timeout: 3))
  }
  func testOtherScreens() {
    launch()
    for page in ["Orte und Notizen", "Zeitpläne", "Livehilfe", "Stimme und Anzeige"] {
      tap(page)
      shot(page)
      app.navigationBars.buttons.firstMatch.tap()
    }
  }
}
