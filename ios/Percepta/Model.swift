import CoreLocation
import Foundation
import UIKit
import UserNotifications
import WeltgraphDB

struct Journey: Codable, Equatable {
  var placeID: UUID?
  var detail: String?
  var destination = ""
  var via = ""
  var line = ""
  var direction = ""
  var anchor = ""
  var confirmed: Date?
  var paused = false
  var title: String { [destination, detail ?? ""].filter { !$0.isEmpty }.joined(separator: ", ") }
  var brief: String {
    [destination, detail ?? "", via, line, direction].filter { !$0.isEmpty }.joined(
      separator: " · ")
  }
}

struct Note: Codable, Identifiable, Equatable {
  var id = UUID()
  var place: String
  var text: String
  var created = Date()
  var until: Date?
  var placeID: UUID?
  var detail: String?
  var kind: Origin?
  var sender: String?
  var duration: DurationChoice?
  var topic: String?
  var focus: Focus?
  func applies(to place: String, on day: Date) -> Bool {
    self.place.cleaned.caseInsensitiveCompare(place.cleaned) == .orderedSame
      && (until ?? .distantFuture) > day
  }
}
struct Item: Codable, Identifiable, Equatable {
  var id = UUID()
  var name: String
  var done = false
}
struct Alarm: Codable, Equatable, Identifiable {
  var id = UUID()
  var text: String
  var date: Date
  var daily: Bool
  var journey: Bool
  var identifier: String { id.uuidString }
  func request(at override: Date? = nil) -> UNNotificationRequest {
    let c = UNMutableNotificationContent()
    c.title = "Percepta"
    c.body =
      journey
      ? "Zeit für deinen Reisehinweis. Bitte prüfe den aktuellen Halt."
      : "Eine persönliche Erinnerung ist fällig."
    c.sound = .default
    let repeats = daily && override == nil
    let parts: Set<Calendar.Component> =
      repeats ? [.hour, .minute] : [.year, .month, .day, .hour, .minute, .second]
    let trigger = UNCalendarNotificationTrigger(
      dateMatching: Calendar.current.dateComponents(parts, from: override ?? date), repeats: repeats
    )
    return UNNotificationRequest(
      identifier: identifier + (override == nil ? "" : "-later"), content: c, trigger: trigger)
  }
}
extension String {
  var cleaned: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
struct Journal: Codable, Equatable {
  var trip = Journey()
  var notes = [Note]()
  var items = [Item]()
  var alarms = [Alarm]()
  var rate: Float = 0.48
  var automatic = true
  var speaker = false
  var quiet = false
  var large = false
  mutating func add(_ text: String) {
    items += text.components(separatedBy: CharacterSet(charactersIn: ",;\n")).map(\.cleaned)
      .filter { !$0.isEmpty }.map { Item(name: $0) }
  }
  mutating func forgetExpired(_ now: Date) {
    notes.removeAll { ($0.until ?? .distantFuture) <= now }
  }
  func currentNotes(at date: Date) -> [Note] {
    notes.filter { note in
      if let id = note.placeID { return trip.placeID == id && note.valid(date) }
      return note.applies(to: trip.destination, on: date)
    }
  }
}
enum SignCheck {
  // Comparison only. Never publish a vehicle direction from fuzzy matching.
  static func agrees(_ first: String, _ second: String) -> Bool {
    func tokens(_ s: String) -> [String] {
      s.uppercased().split(whereSeparator: \.isWhitespace).map(String.init)
    }
    let a = tokens(first)
    return a.count >= 2 && a == tokens(second) && a[0].contains(where: \.isNumber)
      && a.dropFirst().joined().contains(where: \.isLetter)
  }
}
@MainActor @Observable final class Book {
  @ObservationIgnored lazy var dialog = Conversation(book: self)
  var data = Journal()
  var suggestion: Note?
  var shoppingPlaceID: UUID?
  var overrideShopping = false
  var last = ""
  var processing = false
  var error: String?
  var undo: [Item]?
  let voice = Voice()
  private let file: URL
  private var locked = false
  @ObservationIgnored private(set) var revision: UInt64 = 0
  init(file: URL = URL.applicationSupportDirectory.appending(path: "percepta.json")) {
    self.file = file
    if FileManager.default.fileExists(atPath: file.path) {
      do {
        if try Data(contentsOf: file, options: .mappedIfSafe).starts(
          with: Data("SQLite format 3".utf8))
        {
          data = try Graph.read(Database.openReadOnly(path: file.path))
        } else {
          data = try JSONDecoder().decode(Journal.self, from: Data(contentsOf: file))
          data.identify()
          try Graph.store(data, file: file)
        }
        purge()
      } catch {
        locked = true
        self.error =
          "Lokale Daten nicht lesbar. Sie bleiben geschützt. Bitte iPhone entsperren und App neu öffnen."
      }
    }
  }
  func purge() {
    let n = data.notes.count
    data.forgetExpired(.now)
    if n != data.notes.count {
      last = ""
      voice.interruptForMemoryChange()
      if dialog.active {
        dialog.current = nil
        dialog.pending = nil
        dialog.reply = "Angabe abgelaufen."
        dialog.call.send(
          "Eine Angabe ist abgelaufen. Kein altes Ortswissen verwenden. Bitte neu abfragen.",
          quiet: true)
      }
      save()
    }
  }
  @discardableResult func save() -> Bool {
    do {
      guard !locked else { throw CocoaError(.fileReadNoPermission) }
      data.identify()
      try Graph.store(data, file: file)
      revision &+= 1
      return true
    } catch {
      self.error = "Speichern fehlgeschlagen. Bitte Speicher und Zugriff prüfen."
      return false
    }
  }
  func say(_ text: String, force: Bool = false) {
    last = text
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
    if !dialog.active && (data.automatic || force) {
      voice.speak(text, rate: data.rate, speaker: data.speaker)
    }
  }
  func update(_ text: String) {
    if save() { say(text) }
  }
  func changeList(_ text: String, _ action: (inout Journal) -> Void) {
    undo = data.items
    action(&data)
    update(shortAnswers ? "OK" : text)
  }
  func endTrip() {
    let trip = data.trip
    if !trip.anchor.isEmpty
      && !data.currentNotes(at: .now).contains(where: { $0.text == trip.anchor })
    {
      suggestion = Note(
        place: trip.destination, text: trip.anchor, placeID: trip.placeID, detail: trip.detail,
        topic: "Orientierungspunkt")
    }
    overrideShopping = false
    data.trip = Journey()
    for alarm in data.alarms.filter(\.journey) { cancel(alarm) }
    update("Reise beendet")
  }
  func cancel(_ alarm: Alarm) {
    let center = UNUserNotificationCenter.current()
    let ids = [alarm.identifier, alarm.identifier + "-later"]
    center.removePendingNotificationRequests(withIdentifiers: ids)
    center.removeDeliveredNotifications(withIdentifiers: ids)
    data.alarms.removeAll { $0.id == alarm.id }
    save()
  }
  func schedule(_ alarm: Alarm, later: Bool = false) async {
    let center = UNUserNotificationCenter.current()
    do {
      guard try await center.requestAuthorization(options: [.alert, .sound]) else {
        error =
          "Mitteilungen ausgeschaltet. Es kommt keine Erinnerung. Bitte in den Einstellungen erlauben."
        return
      }
      let request = alarm.request(at: later ? .now.addingTimeInterval(600) : nil)
      guard (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() != nil else {
        error = "Bitte eine zukünftige Uhrzeit wählen."
        return
      }
      try await center.add(request)
      if !later { data.alarms.append(alarm) }
      if save() {
        say(later ? "Erneuter Hinweis in zehn Minuten" : "Erinnerung gespeichert")
      } else {
        if !later { data.alarms.removeAll { $0.id == alarm.id } }
        center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
      }
    } catch { self.error = "Erinnerung konnte nicht eingerichtet werden." }
  }
}
