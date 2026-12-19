import WeltgraphDB
import XCTest

@testable import Percepta

@MainActor final class MemoryTests: XCTestCase {
  let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: file)
  }
  func testMigrationPreservesStateAndCreatesRelations() throws {
    var old = Journal()
    old.trip.destination = "Haus"
    old.notes = [Note(place: "Haus", text: "Tür"), Note(place: "Haus", text: "Klingel")]
    old.add("Tee, Milch")
    old.automatic = false
    try JSONEncoder().encode(old).write(to: file)
    let book = Book(file: file)
    XCTAssertNil(book.error)
    let db = try Database.openReadOnly(path: file.path)
    XCTAssertEqual(try db.listFacts().count, 2)
    let places = try db.things(kinds: ["Ort"], limit: nil)
    XCTAssertEqual(places.count, 1)
    XCTAssertEqual(
      try db.reach(thingId: XCTUnwrap(places.first?.thing.id), depth: 1, kinds: [], on: nil).count,
      2)
    XCTAssertEqual(Book(file: file).data.currentNotes(at: .now).count, 2)
    XCTAssertEqual(Book(file: file).data.items, old.items)
  }
  func testThirtyConflictsExpiryAndRestart() throws {
    let book = Book(file: file)
    book.data.automatic = false
    let now = Date()
    let north = UUID()
    let south = UUID()
    var notes = [Note]()
    for i in 1...30 {
      let time = now.addingTimeInterval(Double(i) * 60)
      notes += [
        Note(
          place: "Gemeindehaus", text: "Sperrung\(i)", until: time, placeID: north, detail: "Nord",
          kind: i % 2 == 0 ? .event : .community, sender: "Aushang", topic: "Tür\(i)"),
        Note(
          place: "Gemeindehaus", text: "Klingel\(i)", placeID: north, detail: "Nord",
          topic: "Tür\(i)"),
        Note(
          place: "Gemeindehaus", text: "Fremd\(i)", placeID: south, detail: "Süd", topic: "Tür\(i)"),
      ]
    }
    XCTAssertTrue(book.remember(notes))
    let copy = Book(file: file)
    XCTAssertEqual(copy.data.notes.count, 90)
    for i in 1...30 {
      let end = now.addingTimeInterval(Double(i) * 60)
      let before = copy.data.briefing(
        at: north, now: end.addingTimeInterval(-1), plan: "Haupteingang")
      let after = copy.data.briefing(at: north, now: end)
      XCTAssertTrue(before.contains("Sperrung\(i)."))
      XCTAssertTrue(before.contains("Unterschiedliche Angaben"))
      XCTAssertFalse(after.contains("Sperrung\(i)."))
      XCTAssertFalse(after.contains("Fremd"))
      XCTAssertTrue(after.contains("Klingel\(i)."))
    }
    XCTAssertTrue(copy.forget([], place: north))
    let restored = Book(file: file)
    XCTAssertEqual(restored.data.notes.count, 30)
    XCTAssertFalse(restored.data.briefing(at: north, now: .now).contains("Klingel"))
    let db = try Database.openReadOnly(path: file.path)
    XCTAssertTrue(try db.search(words: "Klingel1", kinds: [], limit: 10).isEmpty)
    XCTAssertThrowsError(try db.sourceText(key: notes[0].id.uuidString)) { error in
      guard case DbError.Invalid(let reason) = error, reason.contains("unknown source") else {
        return XCTFail("Unexpected error: \(error)")
      }
    }
    XCTAssertFalse(try Data(contentsOf: file).contains(Data("Sperrung1".utf8)))
  }
  func testCorrectionScopedPreferencesAndWithdrawal() throws {
    let b = Book(file: file)
    b.data.automatic = false
    let p = UUID()
    b.data.trip = Journey(placeID: p, detail: "Nord", destination: "Markt")
    var n = Note(place: "Markt", text: "AlteKlingel", placeID: p, detail: "Nord")
    let other = Note(place: "Markt", text: "Früherer Besuch", placeID: p, detail: "Nord")
    let pref = Note(
      place: "Markt", text: "Kurz", placeID: p, detail: "Nord", kind: .preference, focus: .quiet)
    XCTAssertTrue(b.remember([n, other, pref]))
    XCTAssertTrue(b.shortAnswers)
    b.overrideShopping = true
    XCTAssertFalse(b.shortAnswers)
    b.overrideShopping = false
    b.data.trip.paused = true
    XCTAssertFalse(b.shortAnswers)
    b.data.trip.paused = false
    n.text = "NeueKlingel"
    XCTAssertTrue(b.remember([n], replacing: n.id))
    let restored = Book(file: file)
    XCTAssertTrue(restored.data.notes.contains(other))
    XCTAssertFalse(restored.data.notes.contains { $0.text == "AlteKlingel" })
    XCTAssertTrue(restored.forget([n.id]))
    XCTAssertFalse(Book(file: file).data.notes.contains { $0.id == n.id })
    XCTAssertTrue(restored.forget([], place: p))
    let empty = Book(file: file)
    XCTAssertEqual(empty.shoppingFocus, .normal)
    XCTAssertEqual(empty.data.trip, Journey())
    XCTAssertTrue(empty.data.notes.isEmpty)
  }
  func testTransferOnlySelectedNoOverwriteAndTamper() throws {
    let b = Book(file: file)
    b.data.automatic = false
    let n = Note(place: "Tor", text: "PrivaterTest", placeID: UUID())
    let (bytes, key) = try Transfer.seal([n])
    XCTAssertFalse(bytes.contains(Data(n.text.utf8)))
    XCTAssertThrowsError(try Transfer.open(bytes, code: "falsch"))
    var bad = bytes
    bad[20] ^= 1
    XCTAssertThrowsError(try Transfer.open(bad, code: key))
    let restored = try Transfer.open(bytes, code: key)
    XCTAssertEqual(restored, [n])
    XCTAssertTrue(b.remember(restored))
    XCTAssertFalse(b.remember([Note(place: "Neu", text: "Fremd"), n]))
    XCTAssertEqual(Book(file: file).data.notes, [n])
    XCTAssertThrowsError(try Transfer.seal([]))
  }
  func testObservationAndOverridesDoNotPersist() throws {
    let b = Book(file: file)
    b.data.automatic = false
    b.data.trip = Journey(destination: "Haus", via: "Ost")
    let shop = UUID()
    let row = Note(
      place: "Laden", text: "Sorte und Preis", placeID: shop, kind: .preference, focus: .price)
    XCTAssertTrue(b.remember([row]))
    XCTAssertEqual(b.shoppingFocus, .normal)
    b.shoppingPlaceID = shop
    XCTAssertEqual(b.shoppingFocus, .price)
    let reply = b.data.compareObservation(["West"])
    XCTAssertTrue(
      reply.contains("Ost") && reply.contains("West") && reply.contains("nicht bestätigt"))
    XCTAssertTrue(b.save())
    let restored = Book(file: file)
    XCTAssertNil(restored.shoppingPlaceID)
    XCTAssertEqual(restored.shoppingFocus, .normal)
    XCTAssertFalse(try Data(contentsOf: file).contains(Data("West".utf8)))
  }
  func testDeadlinePurgesAndClearsReplay() throws {
    let b = Book(file: file)
    b.data.automatic = false
    b.data.notes = [Note(place: "Haus", text: "Umleitung", until: Date.now.addingTimeInterval(-1))]
    b.last = "Umleitung"
    b.purge()
    XCTAssertTrue(b.last.isEmpty)
    XCTAssertTrue(Book(file: file).data.notes.isEmpty)
  }
  func testExternalValidityAndOneSuggestion() throws {
    let b = Book(file: file)
    b.data.automatic = false
    XCTAssertFalse(b.remember([Note(place: "Haus", text: "Unklar", kind: .community)]))
    b.data.trip = Journey(destination: "Haus", anchor: "Rille", confirmed: .now)
    b.endTrip()
    XCTAssertEqual(b.suggestion?.text, "Rille")
    XCTAssertTrue(Book(file: file).data.notes.isEmpty)
    XCTAssertNil(Book(file: file).suggestion)
  }
}
