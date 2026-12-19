import XCTest

@testable import Percepta

final class CoreTests: XCTestCase {
  @MainActor func testPrivateStorageAndTripEnd() throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let book = Book(file: file)
    book.data.automatic = false
    book.data.trip = Journey(destination: "Markt", anchor: "Tor", confirmed: Date(), paused: true)
    book.data.alarms = [false, true].map {
      Alarm(text: "Hinweis", date: Date(), daily: false, journey: $0)
    }
    XCTAssertTrue(book.save())
    XCTAssertEqual(
      try file.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    let restored = Book(file: file)
    XCTAssertTrue(restored.data.trip.paused)
    XCTAssertEqual(restored.data.trip.anchor, "Tor")
    restored.endTrip()
    let ended = Book(file: file)
    XCTAssertEqual(ended.data.trip, Journey())
    XCTAssertEqual(ended.data.alarms.map(\.journey), [false])
  }
  func testNeverMergeDestinations() {
    for pair in [
      ("14 Ost", "14 West"), ("14 Tor 1", "14 Tor 2"), ("14", "14"), ("14 Ost", "41 Ost"), ("", ""),
    ] {
      XCTAssertFalse(SignCheck.agrees(pair.0, pair.1))
    }
    XCTAssertTrue(SignCheck.agrees("14  OST", "14 Ost"))
  }
  func testLocationAndExpiry() {
    let start = Date()
    for i in 1...30 {
      let time = start.addingTimeInterval(Double(i))
      var state = Journal()
      state.trip.destination = "Markt Nord"
      state.notes = [
        Note(place: "Markt Süd", text: "Süd"), Note(place: "Markt Nord", text: "Nord", until: time),
      ]
      XCTAssertEqual(state.currentNotes(at: start).map(\.text), ["Nord"])
      XCTAssertEqual(state.currentNotes(at: time).count, 0)
      state.forgetExpired(time)
      XCTAssertEqual(state.notes.map(\.text), ["Süd"])
    }
  }
  @MainActor func testRestartUndoDelete() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let book = Book(file: file)
    book.data.automatic = false
    book.data.trip.destination = "Markt"
    book.data.notes.append(Note(place: "Markt", text: "Eingang"))
    book.changeList("Liste") { $0.add(" Brot, , Käse\n Milch;") }
    book.changeList("Ändern") { $0.items[1].done.toggle() }
    XCTAssertEqual(book.undo?.map(\.done), [false, false, false])
    let copy = Book(file: file)
    XCTAssertEqual(copy.data.items.map(\.name), ["Brot", "Käse", "Milch"])
    XCTAssertEqual(copy.data.items.last(where: { $0.name == "Käse" })?.done, true)
    XCTAssertEqual(copy.data.currentNotes(at: .now).count, 1)
    copy.data.notes = []
    XCTAssertTrue(copy.save())
    XCTAssertTrue(Book(file: file).data.notes.isEmpty)
  }
  @MainActor func testCorruptFileIsNotOverwritten() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let bad = Data([0, 2, 5])
    try bad.write(to: file)
    let book = Book(file: file)
    XCTAssertNotNil(book.error)
    XCTAssertFalse(book.save())
    XCTAssertEqual(try Data(contentsOf: file), bad)
  }
  func testDiscreetAlarms() {
    let alarm = Alarm(
      text: "Privater Inhalt", date: .now.addingTimeInterval(3600), daily: true, journey: false)
    XCTAssertFalse(alarm.request().content.body.contains(alarm.text))
    XCTAssertEqual(alarm.request().trigger?.repeats, true)
    XCTAssertEqual(alarm.request(at: .now).trigger?.repeats, false)
  }
  @MainActor func testRealOCR() async throws {
    let ui = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 300)).image { ctx in
      UIColor.white.setFill()
      ctx.fill(CGRect(x: 0, y: 0, width: 900, height: 300))
      ("Tomatensuppe 6,50" as NSString).draw(
        at: CGPoint(x: 40, y: 80),
        withAttributes: [.font: UIFont.systemFont(ofSize: 72), .foregroundColor: UIColor.black])
    }
    let cg = try XCTUnwrap(ui.cgImage)
    let lines = try await Task.detached { try LocalReader.lines(in: cg) }.value
    XCTAssertTrue(lines.joined().contains("Tomatensuppe"))
  }
}
