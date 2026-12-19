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
    for _ in 0..<4 {
      if button.waitForExistence(timeout: 1) && button.isHittable { break }
      app.swipeUp()
    }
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
  func testCreateMemory() {
    launch()
    tap("Orte und Notizen")
    tap("Neue Erinnerung")
    let place = app.textFields["Ort"]
    XCTAssertTrue(place.waitForExistence(timeout: 4))
    place.tap()
    place.typeText("Haus")
    let note = app.textFields["Notiz"]
    if !note.exists { app.swipeUp() }
    note.tap()
    note.typeText("Rampe")
    app.swipeUp()
    tap("Speichern")
    XCTAssertTrue(
      app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rampe'")).firstMatch
        .waitForExistence(timeout: 5))
  }
  func testMemory() {
    launch("memory")
    shot("Start mit Erinnerung")
    tap("Orte und Notizen")
    shot("Wissen")
    tap("Neue Erinnerung")
    shot("Eintragen")
    app.swipeUp()
    shot("Gültigkeit")
    app.navigationBars.buttons.firstMatch.tap()
    tap("Gerätewechsel")
    shot("Gerätewechsel")
    app.navigationBars.buttons.firstMatch.tap()
    tap("Klingel links")
    shot("Quelle")
    tap("Woher weißt du das?")
    XCTAssertTrue(app.buttons["Letzte Ansage"].waitForExistence(timeout: 4))
    app.navigationBars.buttons.firstMatch.tap()
    tap("Vergiss diesen Ort")
    shot("Löschvorschau")
    tap("Ort vergessen und Reise beenden")
    app.alerts.buttons["Löschen"].tap()
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Du bestimmst'")).firstMatch
        .waitForExistence(timeout: 4))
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
    for page in ["Orte und Notizen", "Zeitpläne", "Gespräch und Zeitkonto", "Stimme und Anzeige"] {
      tap(page)
      shot(page)
      app.navigationBars.buttons.firstMatch.tap()
    }
  }

  func testVoiceSettingsAndConsentAtLargeSize() {
    app.launchArguments = [
      "-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-perceptaUITest", "consent",
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
    ]
    app.launch()
    tap("Stimme und Anzeige")
    shot("Einstellungen groß")
    tap("GPT Live · Stimme und Zeitkonto")
    XCTAssertTrue(app.buttons["Hörprobe mit Nuri abspielen"].waitForExistence(timeout: 4))
    shot("Zeitkonto groß")
    app.navigationBars.buttons.firstMatch.tap()
    app.navigationBars.buttons.firstMatch.tap()
    tap("Mit Percepta sprechen")
    shot("Freigabe groß")
    app.swipeUp()
    shot("Freigabe groß unten")
    XCTAssertTrue(app.buttons["Zustimmen und sprechen"].isHittable)
    tap("Abbrechen")
    XCTAssertTrue(app.buttons["Mit Percepta sprechen"].waitForExistence(timeout: 5))
  }

  func testConsentScreen() {
    launch("consent")
    tap("Mit Percepta sprechen")
    XCTAssertTrue(app.buttons["Zustimmen und sprechen"].waitForExistence(timeout: 4))
    shot("Freigabe")
    app.buttons["Abbrechen"].tap()
    XCTAssertTrue(app.buttons["Mit Percepta sprechen"].waitForExistence(timeout: 4))
  }
  func testSpokenEntry() {
    launch()
    let button = app.buttons["Mit Percepta sprechen"]
    XCTAssertTrue(button.waitForExistence(timeout: 4))
    button.tap()
    XCTAssertTrue(app.buttons["Stopp"].waitForExistence(timeout: 4))
    shot("Gespräch")
    app.staticTexts["Gespräch"].twoFingerTap()
    XCTAssertTrue(button.waitForExistence(timeout: 4))
    app.staticTexts["Was möchtest du tun?"].twoFingerTap()
    XCTAssertTrue(app.buttons["Stopp"].waitForExistence(timeout: 4))
    app.buttons["Stopp"].tap()
  }
}
