import CoreLocation
import Foundation
import UIKit
import UserNotifications

struct Journey: Codable, Equatable {
  var destination = ""
  var via = ""
  var line = ""
  var direction = ""
  var anchor = ""
  var confirmed: Date?
  var paused = false
  var brief: String {
    [destination, via, line, direction].filter { !$0.isEmpty }.joined(separator: " · ")
  }
}

struct Note: Codable, Identifiable, Equatable {
  var id = UUID()
  var place: String
  var text: String
  var created = Date()
  var until: Date?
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
struct Alarm: Codable, Identifiable {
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
struct Journal: Codable {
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
    notes.filter { $0.applies(to: trip.destination, on: date) }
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
  var data = Journal()
  var last = ""
  var processing = false
  var error: String?
  var undo: [Item]?
  let voice = Voice()
  private let file: URL
  private var locked = false
  init(file: URL = URL.applicationSupportDirectory.appending(path: "percepta.json")) {
    self.file = file
    if FileManager.default.fileExists(atPath: file.path) {
      do {
        data = try JSONDecoder().decode(Journal.self, from: Data(contentsOf: file))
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
    if n != data.notes.count { save() }
  }
  @discardableResult func save() -> Bool {
    do {
      guard !locked else { throw CocoaError(.fileReadNoPermission) }
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(data).write(to: file, options: [.atomic, .completeFileProtection])
      var local = file
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try local.setResourceValues(values)
      return true
    } catch {
      self.error = "Speichern fehlgeschlagen. Bitte Speicher und Zugriff prüfen."
      return false
    }
  }
  func say(_ text: String, force: Bool = false) {
    last = text
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
    if data.automatic || force { voice.speak(text, rate: data.rate, speaker: data.speaker) }
  }
  func update(_ text: String) {
    if save() { say(text) }
  }
  func changeList(_ text: String, _ action: (inout Journal) -> Void) {
    undo = data.items
    action(&data)
    update(data.quiet ? "OK" : text)
  }
  func endTrip() {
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
