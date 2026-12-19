import AVFoundation
import XCTest

@testable import Percepta

@MainActor final class DialogTests: XCTestCase {
  func fixture(_ path: URL = URL.temporaryDirectory.appending(path: UUID().uuidString)) -> Book {
    let b = Book(file: path)
    b.data.automatic = false
    b.dialog.simulate = true
    return b
  }
  func testTripAndSource() async {
    let b = fixture()
    let d = b.dialog
    _ = await d.apply(
      [
        .init("ziel", "Hauptbahnhof"), .init("eingang", "West"), .init("linie", "8"),
        .init("richtung", "Ost"), .init("punkt", "Aufzug"),
      ], "Ich will zum Bahnhof")
    XCTAssertTrue(d.reply.contains("Aufzug"))
    XCTAssertTrue(d.reply.contains("Ost"))
    _ = await d.apply([.init("reiseende")], "Reise beenden")
    _ = await d.apply([.init("bestaetigen")], "Nein")
    XCTAssertEqual(b.data.trip.destination, "Hauptbahnhof")
    d.stop()
    XCTAssertFalse(b.data.trip.paused)
  }
  func testShopping() async {
    let path = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let b = fixture(path)
    let d = b.dialog
    _ = await d.apply(
      [
        .init("einkaufen", "Brot, Milch"), .init("ersetzen", "Milch", wert: "Haferdrink"),
        .init("abhaken", "Brot"), .init("rueckgaengig"), .init("liste"),
      ], "Einkauf")
    XCTAssertEqual(d.list, "Offen sind Brot, Haferdrink.")
    XCTAssertEqual(fixture(path).data.items.count, 2)
  }
  func testWorldGraph() async {
    let path = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let b = fixture(path)
    let d = b.dialog
    _ = await d.apply(
      [.init("merken", "Eingang links", ort: "Laden", wert: "heute"), .init("bestaetigen")],
      "Merk dir den Eingang")
    XCTAssertTrue(b.data.notes.isEmpty)
    _ = await d.apply([.init("bestaetigen")], "Ja, bitte speichern.")
    let fresh = fixture(path)
    let r = fresh.dialog
    _ = await r.apply([.init("wissen", ort: "Laden")], "Was weißt du über den Laden?")
    XCTAssertTrue(r.reply.contains("Eingang links"))
    _ = await r.apply([.init("korrigieren", "Eingang rechts")], "Korrigier das")
    _ = await r.apply([.init("bestaetigen")], "Ja.")
    XCTAssertEqual(fresh.data.notes.first?.text, "Eingang rechts")
    _ = await r.apply([.init("vergessen")], "Vergiss das")
    XCTAssertEqual(fresh.data.notes.count, 1)
    _ = await r.apply([.init("bestaetigen")], "Ja")
    XCTAssertTrue(fixture(path).data.notes.isEmpty)
  }
  func testPrivateReader() async {
    let b = fixture()
    let d = b.dialog
    _ = await d.apply([.init("lesen", "Lesebeispiel")], "Test")
    _ = await d.apply([.init("lesen", "Summe")], "Was kostet das?")
    XCTAssertTrue(d.reply.localizedCaseInsensitiveContains("Euro"), d.reply)
    d.stop()
    XCTAssertTrue(d.pages.isEmpty)
    XCTAssertFalse(d.call.running)
  }
  func testTimeAndConsent() async {
    let b = fixture()
    let d = b.dialog
    _ = await d.apply([.init("wecker", "Termin", wert: "08:00")], "Erinnere mich")
    guard case .alarm(let a) = d.pending else { return XCTFail(d.reply) }
    XCTAssertEqual(a.text, "Termin")
    _ = await d.apply([.init("abbrechen")], "Abbrechen")
    XCTAssertTrue(b.data.alarms.isEmpty)
    _ = await d.apply([.init("kamera_an")], "Was siehst du?")
    XCTAssertFalse(d.call.video)
    d.deadline = .distantPast
    _ = await d.apply([.init("bestaetigen")], "Ja")
    XCTAssertTrue(d.reply.contains("abgelaufen"))
    XCTAssertTrue(Call.stopRequested("Bitte jetzt Live beenden."))
    XCTAssertFalse(Call.stopRequested("Kamera aus"))
  }
  func testFollowup() async {
    let b = fixture()
    let d = b.dialog
    d.pages = [["Tomatensuppe", "4,20 €", "Enthält Milch"]]
    _ = await d.apply([.init("lesen", "Preis")], "Preis")
    XCTAssertTrue(d.reply.contains("4,20"))
    _ = await d.apply([.init("lesen", "Allergene")], "Allergene")
    XCTAssertTrue(d.reply.contains("Milch"))
    XCTAssertTrue(d.reply.contains("Keine Aussage"))
    _ = await d.apply([.init("lesen", "Seiten löschen")], "Seiten löschen")
    XCTAssertTrue(d.pages.isEmpty)
  }
  func testUnknownAndStale() async {
    let b = fixture()
    let d = b.dialog
    _ = await d.apply([.init("merken", "Stufe", ort: "Park")], "Merken")
    d.stop()
    _ = await d.apply([.init("bestaetigen")], "Ja")
    _ = await d.apply([.init("execute", "Notiz löschen")], "Ja")
    XCTAssertTrue(b.data.notes.isEmpty)
    XCTAssertTrue(d.reply.contains("Keine Änderung"))
  }
  func testGraphBeforeClarification() async {
    let b = fixture()
    let d = b.dialog
    XCTAssertTrue(b.remember([Note(place: "Sonnenmarkt", text: "Eingang links")]))
    _ = await d.apply(
      [.init("nachfrage", "Welcher Markt?")], "Was weißt du noch über den Eingang beim Sonnenmarkt?"
    )
    XCTAssertTrue(d.reply.contains("Eingang links"))
    XCTAssertTrue(b.data.trip.destination.isEmpty)
    XCTAssertTrue(Call.claimsWrite("Ich habe das gespeichert."))
    XCTAssertFalse(Call.claimsWrite("Das wurde nicht gespeichert."))
  }
  func testReceiptRequiresCommittedMutation() async throws {
    let b = fixture()
    let d = b.dialog
    d.setup()
    let handle = try XCTUnwrap(d.call.onAction)
    let draft = await handle([.init("merken", "Seitentür", ort: "Kino")], "Merke dir die Seitentür")
    XCTAssertFalse(draft.1)
    let saved = await handle([.init("bestaetigen")], "Ja")
    XCTAssertTrue(saved.1)
    let read = await handle([.init("wissen", ort: "Kino")], "Was weißt du über das Kino?")
    XCTAssertFalse(read.1)
    let added = await handle([.init("einkaufen", "Äpfel")], "Äpfel auf die Liste")
    XCTAssertTrue(added.1)
  }
  func testRecordings() throws {
    for name in ["intro", "consent", "ready", "testA", "stop"] {
      let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "m4a"))
      XCTAssertGreaterThan(try AVAudioPlayer(contentsOf: url).duration, 0.5)
    }
  }
}
