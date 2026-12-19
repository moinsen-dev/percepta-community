import AVFoundation
import XCTest

@testable import Percepta

@MainActor final class DialogTests: XCTestCase {
  func fixture() -> Book {
    let b = Book(file: .temporaryDirectory.appending(path: UUID().uuidString))
    b.data.automatic = false
    b.dialog.simulate = true
    return b
  }
  func testTripAndSource() async {
    let b = fixture()
    let d = b.dialog
    for word in [
      "Ziel", "Hauptbahnhof", "Eingang West", "Linie 8", "Richtung Ost", "Punkt Aufzug", "Pause",
      "Fortsetzen", "Reiseplan",
    ] { await d.execute(word) }
    XCTAssertTrue(d.reply.contains("Aufzug"))
    XCTAssertTrue(d.reply.contains("Ost"))
    await d.execute("Quelle")
    XCTAssertTrue(d.reply.contains("Reiseplan"))
    await d.execute("Reise beenden")
    await d.execute("nein")
    XCTAssertEqual(b.data.trip.destination, "Hauptbahnhof")
    await d.execute("Stopp")
    XCTAssertTrue(b.data.trip.paused)
  }
  func testShopping() async {
    let b = fixture()
    let d = b.dialog
    for word in [
      "Einkaufsliste", "Brot und Milch", "ersetze Milch durch Haferdrink", "Hab ich", "Rückgängig",
      "Liste vorlesen",
    ] { await d.execute(word) }
    XCTAssertTrue(d.reply.contains("Brot, Haferdrink"), d.reply)
    XCTAssertEqual(b.data.items.count, 2)
  }
  func testWorldGraph() async {
    let b = fixture()
    let d = b.dialog
    for word in ["Ziel Laden", "Merk dir Eingang links", "nur heute", "Ortswissen"] {
      await d.execute(word)
    }
    XCTAssertTrue(d.reply.contains("Eingang links"), d.reply)
    for word in ["Korrigieren", "Eingang rechts", "Ortswissen"] { await d.execute(word) }
    XCTAssertTrue(d.reply.contains("Eingang rechts"), d.reply)
    await d.execute("Notiz löschen")
    XCTAssertEqual(b.data.notes.count, 1)
    await d.execute("Ja")
    XCTAssertTrue(b.data.notes.isEmpty)
  }
  func testPrivateReader() async {
    let b = fixture()
    let d = b.dialog
    await d.execute("Lesebeispiel")
    await d.execute("Summe")
    XCTAssertTrue(d.reply.localizedCaseInsensitiveContains("Euro"), d.reply)
    await d.execute("Ruhe")
    XCTAssertTrue(d.pages.isEmpty)
    XCTAssertFalse(d.call.running)
  }
  func testTimeAndConsent() async {
    let b = fixture()
    let d = b.dialog
    await d.execute("Erinnere mich um 8 Uhr an den Termin")
    guard case .alarm(let a) = d.step else { return XCTFail(d.reply) }
    XCTAssertEqual(a.text, "den Termin")
    await d.execute("Abbrechen")
    XCTAssertTrue(b.data.alarms.isEmpty)
    d.call.server = nil
    await d.execute("Livegespräch")
    XCTAssertTrue(d.reply.contains("fehlt"))
    d.step = .live(true, 60)
    await d.execute("Ja")
    XCTAssertFalse(d.call.running)
    XCTAssertTrue(d.reply.contains("nicht gestartet"))
    XCTAssertTrue(Call.stopRequested("Bitte jetzt Live beenden."))
    XCTAssertFalse(Call.stopRequested("Kamera einschalten"))
  }
  func testFollowup() async {
    let b = fixture()
    let d = b.dialog
    d.pages = [["Tomatensuppe", "4,20 €", "Enthält Milch"]]
    await d.execute("Preis")
    XCTAssertTrue(d.reply.contains("4,20"))
    await d.execute("Allergene")
    XCTAssertTrue(d.reply.contains("Milch"))
    XCTAssertTrue(d.reply.contains("Keine Aussage"))
    await d.execute("Seiten löschen")
    XCTAssertTrue(d.pages.isEmpty)
    XCTAssertTrue(Call.localRequested("Percepta, lokal!"))
    XCTAssertFalse(Call.localRequested("Lokal ist es hell"))
  }
  func testRecordings() throws {
    for name in [
      "help", "welcome", "again", "sample", "testA", "items", "retry", "goal", "stop",
      "confirmAudio", "confirmVideo",
    ] {
      let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "m4a"))
      XCTAssertGreaterThan(try AVAudioPlayer(contentsOf: url).duration, 0.5)
    }
  }
}
