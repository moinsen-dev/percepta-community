import CryptoKit
import Foundation
import WeltgraphDB

enum Origin: String, Codable, CaseIterable {
  case preference = "Vorliebe"
  case experience = "Eigene Erfahrung"
  case event = "Veranstalter"
  case community = "Hinweis anderer"
  var external: Bool { self == .event || self == .community }
}
enum DurationChoice: String, Codable, CaseIterable {
  case today = "Nur heute"
  case review = "Bis zum Umbau"
  case fixed = "Bis zum Datum"
  case always = "Immer an diesem Ort"
}
enum Focus: String, Codable, CaseIterable {
  case normal = "Eigene Vorliebe"
  case quiet = "Beim Einkauf kurz antworten"
  case price = "Beim Einkauf nur Sorte und Preis"
  case loud = "Beim Einkauf ausführlich antworten"
}
struct Place: Codable, Equatable, Identifiable {
  var id = UUID()
  var name: String
  var detail: String
  var title: String { [name, detail].filter { !$0.isEmpty }.joined(separator: ", ") }
}
extension Note {
  var origin: Origin { kind ?? .experience }
  var location: Place { Place(id: placeID ?? id, name: place, detail: detail ?? "") }
  var why: String {
    let author = origin.external ? sender ?? "Unbekannt" : "von dir"
    let limit =
      until.map { (duration == .review ? ", zu prüfen am " : ", gültig bis ") + $0.formatted() }
      ?? ", bis zum Widerruf"
    let source = origin.external ? "\(origin.rawValue) von \(author)" : origin.rawValue
    return "\(source) für \(location.title), erfasst am \(created.formatted())\(limit)."
  }
  var summary: String {
    let prefix =
      origin == .community
      ? "Unbestätigt. " : origin == .experience ? "Eigene Notiz, vor Ort erneut prüfen. " : ""
    return prefix + text + ". " + why
  }
  func valid(_ day: Date) -> Bool {
    !place.cleaned.isEmpty && !text.cleaned.isEmpty && created <= day
      && (until ?? .distantFuture) > day
      && (!origin.external || (until != nil && !(sender ?? "").cleaned.isEmpty))
      && (duration != .review || until != nil)
  }
}
extension Journal {
  func compareObservation(_ lines: [String]) -> String {
    guard !trip.paused, !lines.isEmpty, !trip.destination.isEmpty else {
      return "Kein Vergleich möglich. Bitte erneut prüfen."
    }
    return "Eigener Plan. " + trip.brief + ". Gelesen auf der Aufnahme. "
      + lines.joined(separator: ". ")
      + ". Eine Übereinstimmung ist nicht bestätigt. Bei Abweichung vor Ort nachfragen."
  }
  var places: [Place] {
    var seen = Set<UUID>()
    return notes.map(\.location).filter { seen.insert($0.id).inserted }
  }
  func matching(_ name: String, detail: String) -> Place? {
    let matches = places.filter {
      $0.name.cleaned.caseInsensitiveCompare(name.cleaned) == .orderedSame
        && $0.detail.cleaned.caseInsensitiveCompare(detail.cleaned) == .orderedSame
    }
    return matches.count == 1 ? matches.first : nil
  }
  mutating func identify() {
    for i in notes.indices where notes[i].placeID == nil {
      let name = notes[i].place.cleaned
      let previous = notes.first {
        $0.placeID != nil && $0.place.cleaned.caseInsensitiveCompare(name) == .orderedSame
          && ($0.detail ?? "") == (notes[i].detail ?? "")
      }
      notes[i].placeID = previous?.placeID ?? UUID()
    }
    if trip.placeID == nil {
      trip.placeID = matching(trip.destination, detail: trip.detail ?? "")?.id
    }
  }
  func briefing(at id: UUID, now: Date, plan: String = "") -> String {
    let known = notes.filter { $0.placeID == id && $0.valid(now) }
    guard !known.isEmpty else { return "Keine gültigen Hinweise." }
    var parts = [String]()
    let grouped = Dictionary(
      grouping: known, by: { ($0.topic ?? "Allgemein").cleaned.lowercased() })
    if grouped.values.contains(where: { Set($0.map(\.text)).count > 1 })
      || (!plan.isEmpty && known.contains(where: { $0.origin != .preference && $0.text != plan }))
    {
      parts.append("Unterschiedliche Angaben. Bitte vor Ort prüfen. Keine Auswahl getroffen.")
    }
    for external in [false, true] {
      let rows = known.filter { $0.origin.external == external }
      if !rows.isEmpty {
        parts.append(external ? "Öffentliche Hinweise, lokal erfasst." : "Persönliche Angaben.")
        parts += rows.map(\.summary)
      }
    }
    return parts.joined(separator: " ")
  }
}
enum Graph {
  static func encode<T: Encodable>(_ value: T) throws -> String {
    String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
  }
  static func read(_ db: Database) throws -> Journal {
    guard let body = try db.sourceText(key: "state") else { throw CocoaError(.fileReadCorruptFile) }
    var state = try JSONDecoder().decode(Journal.self, from: Data(body.utf8))
    let facts = try db.listFacts()
    var records = [UUID: Note]()
    for fact in facts {
      guard let payload = try db.sourceText(key: fact.sourceKey) else {
        throw CocoaError(.fileReadCorruptFile)
      }
      let note = try JSONDecoder().decode(Note.self, from: Data(payload.utf8))
      guard note.id.uuidString == fact.sourceKey, note.text == fact.value, records[note.id] == nil
      else { throw CocoaError(.fileReadCorruptFile) }
      records[note.id] = note
    }
    for node in try db.things(kinds: ["Ort"], limit: nil) {
      let edges = try db.reach(thingId: node.thing.id, depth: 1, kinds: [], on: nil)
      for edge in edges {
        guard let id = UUID(uuidString: edge.thing.name),
          let note = records.removeValue(forKey: id), note.placeID?.uuidString == node.thing.name
        else { throw CocoaError(.fileReadCorruptFile) }
        state.notes.append(note)
      }
    }
    guard records.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    state.notes.sort { $0.created > $1.created }
    return state
  }
  static func store(_ state: Journal, file: URL) throws {
    let db = try Database.open(path: ":memory:")
    try db.addThingKind(name: "Ort", parent: nil)
    try db.addThingKind(name: "Erinnerung", parent: nil)
    try db.addRelationKind(name: "hatAngabe")
    var base = state
    base.notes = []
    let clock = ISO8601DateFormatter()
    _ = try db.addSource(
      source: NewSource(
        key: "state", kind: "Auftrag", at: clock.string(from: .now), text: try encode(base)))
    for n in state.notes {
      let place = ThingRef(kind: "Ort", name: n.location.id.uuidString)
      let item = ThingRef(kind: "Erinnerung", name: n.id.uuidString)
      let source = NewSource(
        key: n.id.uuidString, kind: n.origin.rawValue, at: clock.string(from: n.created),
        text: try encode(n))
      let key = try db.addSource(source: source)
      _ = try db.addBatch(
        sourceId: key,
        batch: Batch(
          names: [NewName(thing: place, name: n.location.title)],
          relations: [
            NewRelation(fromThing: place, toThing: item, kind: "hatAngabe", evidence: n.why)
          ], facts: [NewFact(thing: item, value: n.text, evidence: n.why)]))
    }
    let parent = file.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
    var staging = parent.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: staging) }
    try db.exportBytes().write(to: staging, options: [.completeFileProtection, .atomic])
    var flags = URLResourceValues()
    flags.isExcludedFromBackup = true
    try staging.setResourceValues(flags)
    var verified = try read(Database.openReadOnly(path: staging.path))
    verified.notes.sort { $0.id.uuidString < $1.id.uuidString }
    base.notes = state.notes.sorted { $0.id.uuidString < $1.id.uuidString }
    guard verified == base else { throw CocoaError(.fileReadCorruptFile) }
    guard rename(staging.path, file.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
  }
}
enum Transfer {
  static func seal(_ selection: [Note], now: Date = .now) throws -> (Data, String) {
    guard !selection.isEmpty, selection.count <= 1000, selection.allSatisfy({ $0.valid(now) })
    else {
      throw CocoaError(.validationMissingMandatoryProperty)
    }
    let key = SymmetricKey(size: .bits256)
    let box = try AES.GCM.seal(JSONEncoder().encode(selection), using: key)
    guard let bytes = box.combined, bytes.count <= 8_000_000 else {
      throw CocoaError(.fileWriteUnknown)
    }
    return (bytes, key.withUnsafeBytes { Data($0).base64EncodedString() })
  }
  static func open(_ bytes: Data, code: String, now: Date = .now) throws -> [Note] {
    guard bytes.count <= 8_000_000, let key = Data(base64Encoded: code.cleaned), key.count == 32
    else { throw CocoaError(.fileReadCorruptFile) }
    let clear = try AES.GCM.open(AES.GCM.SealedBox(combined: bytes), using: SymmetricKey(data: key))
    let notes = try JSONDecoder().decode([Note].self, from: clear)
    guard !notes.isEmpty, notes.count <= 1000, Set(notes.map(\.id)).count == notes.count,
      notes.allSatisfy({ $0.valid(now) && $0.placeID != nil })
    else { throw CocoaError(.fileReadCorruptFile) }
    return notes
  }
}
