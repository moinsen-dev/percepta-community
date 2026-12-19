import AVFoundation
import SwiftUI

struct OperationRequest: Codable, Equatable {
  let action: String
  var text: String
  var ort: String
  var wert: String
  init(_ action: String, _ text: String = "", ort: String = "", wert: String = "") {
    self.action = action
    self.text = text
    self.ort = ort
    self.wert = wert
  }
}
enum PendingAction {
  case memory(Note, UUID?)
  case delete(Note)
  case erase(Place)
  case alarm(Alarm)
  case cancel(Alarm)
  case navigate(URL)
  case endTrip, clean, camera, location
  case read(String)
}

@MainActor @Observable final class Conversation {
  unowned let book: Book
  let call = Call()
  let locator = Locator()
  var pending: PendingAction?
  var deadline = Date.distantPast
  var showing = false
  var active: Bool { showing || call.running }
  var consent = false
  var busy = false
  var simulate = false
  var reply = ""
  var current: UUID?
  var pages = [[String]]()
  var line = 0
  var page = 0
  var session = UUID()
  let capture = StillCamera()
  var requestedPage: Home.Page?
  init(book: Book) { self.book = book }
  static func normal(_ raw: String) -> String {
    raw.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
  }
  static func yes(_ input: String) -> Bool {
    [
      "ja", "ja bitte", "ja bitte speichern", "ja speichern", "bitte speichern", "speichern",
      "ja mach das", "mach das", "bestätigen", "ich bestätige", "ja bitte einschalten",
      "ja bitte löschen", "ja löschen", "ja bitte dauerhaft", "ja dauerhaft", "ja genau",
      "ja bitte merken", "ja gerne", "ja bitte mach das",
    ].contains(normal(input))
  }
  static func no(_ input: String) -> Bool {
    ["nein", "nein danke", "abbrechen", "lieber nicht", "nein bitte nicht"].contains(normal(input))
  }
  func setup() {
    book.voice.routeLost = { [weak self] in self?.stop(silent: true) }
    call.onEnd = { [weak self] message in
      guard let self else { return }
      self.reset()
      self.showing = true
      self.reply = message
      if !self.simulate {
        if message.hasPrefix("Gespräch beendet") {
          self.book.preview("stop")
        } else {
          self.book.voice.speak(message, rate: self.book.data.rate, speaker: self.book.data.speaker)
        }
      }
    }
    call.waitingForConfirmation = { [weak self] in self?.pending != nil }
    call.onCameraOff = { [weak self] in self?.pending = nil }
    call.onAction = { [weak self] ops, words in
      guard let self else { return ("App geschlossen.", false) }
      let revision = self.book.revision
      let answer = await self.apply(ops, words)
      return (answer, self.book.revision != revision)
    }
  }
  func open() {
    if consent {
      accept()
      return
    }
    if active {
      stop()
      return
    }
    guard !book.voice.needsApproval else {
      book.voice.problem = "Kopfhörer getrennt. Bitte Audioausgabe bestätigen."
      return
    }
    setup()
    book.voice.stop()
    book.last = ""
    reply = ""
    showing = true
    if simulate {
      consent = ProcessInfo.processInfo.arguments.contains("consent")
      return
    }
    if !UserDefaults.standard.bool(forKey: "liveConsent4") {
      consent = true
      book.voice.speak(Self.disclosure, rate: 0.48, speaker: false, prompt: "consent")
      return
    }
    start()
  }
  static let disclosure =
    "OpenAI erhält Ton und die jeweils benötigten App-Daten. Die Kamera bleibt aus, bis du sie freigibst. Das Testkonto bezahlt bis zu zwei Minuten pro Gespräch. Mit zwei Fingern zustimmen und starten, mit VoiceOver zweimal. Gilt auch für spätere Starts."
  func accept() {
    guard consent else { return }
    consent = false
    UserDefaults.standard.set(true, forKey: "liveConsent4")
    start()
  }
  func start() {
    book.voice.stop()
    guard !busy, !call.running else { return }
    busy = true
    reply = ""
    let token = session
    Task {
      if let server = call.server {
        await call.check(server)
        guard session == token else { return }
        busy = false
        if !call.pending, call.seconds >= 15 {
          let selected = UserDefaults.standard.integer(forKey: "liveSeconds")
          let limit = [15, 30, 60, 120].contains(selected) ? selected : 120
          call.begin(server, duration: min(limit, call.seconds))
          return
        }
      }
      guard session == token else { return }
      busy = false
      reply =
        (call.server == nil ? "Gesprächszugang fehlt." : call.status)
        + " Einkauf, Reise, Lesen und Notizen bleiben auf dem iPhone verfügbar."
      book.voice.speak(reply, rate: book.data.rate, speaker: book.data.speaker)
    }
  }
  func reset() {
    session = UUID()
    pending = nil
    current = nil
    busy = false
    consent = false
    locator.callback = nil
    locator.busy = false
    clearPicture()
    reply = ""
    book.last = ""
  }
  func stop(silent: Bool = false) {
    let connected = call.running
    call.onEnd = nil
    call.end()
    book.voice.stop()
    reset()
    showing = false
    if !silent && connected && !simulate {
      book.voice.speak(
        "Gestoppt. Mikrofon und Kamera sind aus.", rate: book.data.rate, speaker: book.data.speaker,
        prompt: "stop")
    }
  }
  func clearPicture() {
    capture.cancel()
    pages = []
    line = 0
    page = 0
  }
  func say(_ text: String, from: String = "") { reply = text }
  func ask(_ operation: PendingAction, _ question: String) -> String {
    pending = operation
    deadline = Date().addingTimeInterval(35)
    return question + " Bitte mit Ja oder Nein antworten."
  }
  func apply(_ ops: [OperationRequest], _ words: String) async -> String {
    let token = session
    guard !ops.isEmpty, ops.count <= 5 else { return "Keine eindeutige Aktion. Bitte nachfragen." }
    let result: String
    if let action = pending, Self.yes(words) {
      guard
        !Self.normal(words).contains("dauerhaft")
          || {
            if case .memory(let n, _) = action { return n.duration == .always }
            return false
          }()
      else {
        pending = nil
        reply = "Bitte die gewünschte Gültigkeit erneut angeben."
        return reply
      }
      pending = nil
      guard deadline > Date() else {
        reply = "Bestätigung abgelaufen. Bitte erneut beauftragen."
        return reply
      }
      result = await confirm(action)
    } else if Self.no(words) || ops.first?.action == "abbrechen" {
      pending = nil
      result = "Abgebrochen."
    } else {
      pending = nil
      var replies = [String]()
      for op in ops {
        guard token == session, !Task.isCancelled else { return "Gespräch beendet." }
        let answer = await perform(op, words)
        guard session == token else { return "Gespräch beendet." }
        if let error = book.error {
          book.error = nil
          replies.append(error)
          break
        }
        replies.append(answer)
        if pending != nil { break }
      }
      result = replies.joined(separator: " ")
    }
    guard token == session else { return "Gespräch beendet." }
    reply = result
    if !simulate && !UserDefaults.standard.bool(forKey: "noHaptics") {
      UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    return result
  }
}
