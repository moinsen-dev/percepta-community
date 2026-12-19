import AVFoundation
import AudioToolbox
import Speech
import SwiftUI

enum DialogStep {
  case idle, destination, items
  case live(Bool, Int)
  case endTrip
  case bookmark(Note)
  case erase(UUID)
  case forget(Place)
  case alarm(Alarm)
  case cancelAlarm(Alarm)
  case person(String)
  case navigate(URL)
  case choose([Place])
  case note
  case duration(Note)
  case review(Note)
  case edit(Note)
}
@MainActor @Observable final class Conversation {
  unowned let book: Book
  let call = Call()
  let locator = Locator()
  var step = DialogStep.idle
  var active = false
  var showing = false
  var reply = ""
  var heard = ""
  var source = "Lokale Bedienung"

  var prompt: String?
  var listening = false
  var pages = [[String]]()
  var line = 0
  var page = 0
  var busy = false
  var inputID = UUID()
  var speechTask: Task<Void, Never>?
  var debounce: Task<Void, Never>?
  var current: UUID?
  var simulate = false
  var session = UUID()
  let capture = StillCamera()
  init(book: Book) { self.book = book }
  func setup() {
    book.voice.routeLost = { [weak self] in self?.stop(silent: true) }
    call.onEnd = { [weak self] message in
      guard let self else { return }
      if self.call.localRequested {
        self.call.localRequested = false
        self.open()
        return
      }
      self.showing = true
      self.active = false
      self.step = .idle
      self.book.voice.inDialog = false
      self.reply = message
      self.source = "Liveverbindung"
      self.prompt = nil
      self.book.voice.speak(message, rate: self.book.data.rate, speaker: self.book.data.speaker)
    }
  }
  func feedback(_ success: Bool = true) {
    if !UserDefaults.standard.bool(forKey: "noHaptics") {
      UINotificationFeedbackGenerator().notificationOccurred(success ? .success : .warning)
    }
  }
  func open() {
    if active || call.running {
      stop()
      return
    }
    guard !book.voice.needsApproval else {
      book.voice.problem = "Kopfhörer getrennt. Bitte Audioausgabe bestätigen."
      return
    }
    setup()
    book.voice.stop()
    book.voice.inDialog = true
    showing = true
    active = true
    session = UUID()
    book.last = ""
    step = .idle
    say(
      "Was möchtest du tun? Sag zum Beispiel Ziel Bahnhof, Einkaufsliste, Foto lesen oder Livegespräch. Mit Stopp beendest du den Sprachmodus.",
      clip: "help")
  }
  func stop(silent: Bool = false, pause: Bool = true) {
    session = UUID()
    active = false
    busy = false
    listening = false
    step = .idle
    locator.callback = nil
    locator.busy = false
    speechTask?.cancel()
    debounce?.cancel()
    clearPicture()
    book.voice.stopID = UUID()
    book.voice.stop()
    book.voice.inDialog = false
    call.onEnd = nil
    call.end()
    if pause && !book.data.trip.destination.isEmpty {
      book.data.trip.paused = true
      book.save()
    }
    showing = false
    heard = ""
    reply = ""
    source = "Lokale Bedienung"
    prompt = nil
    book.last = ""
    current = nil
    feedback(false)
    if !silent && !simulate {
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
  func say(_ text: String, from: String = "Lokale Bedienung", clip: String? = nil) {
    guard !text.isEmpty else { return }
    reply = text
    source = from
    prompt = clip
    book.last = ""
    guard active && !simulate else { return }
    speechTask?.cancel()
    debounce?.cancel()
    listening = false
    heard = ""
    let token = UUID()
    inputID = token
    book.voice.stop()
    book.voice.speak(text, rate: book.data.rate, speaker: book.data.speaker, prompt: clip)
    speechTask = Task { [weak self] in
      guard let self else { return }
      try? await Task.sleep(for: .milliseconds(220))
      guard self.ready(token) else { return }
      // Let speech recognition hear an interruption during a long answer.
      if self.book.voice.speaking {
        await self.listen(token, interruptOnly: true)
      }
      while self.ready(token) && self.book.voice.speaking {
        try? await Task.sleep(for: .milliseconds(70))
      }
      guard self.ready(token) else { return }
      try? await Task.sleep(for: .milliseconds(250))
      guard self.ready(token) else { return }
      await self.listen(token, interruptOnly: false)
    }
  }
  func ready(_ token: UUID) -> Bool {
    active && inputID == token && !Task.isCancelled && !call.running
  }
  func listen(_ token: UUID, interruptOnly: Bool) async {
    let id = UUID()
    let voice = book.voice
    let task = Task { [weak self] in
      guard let self, self.ready(token) else { return }
      await voice.dictate(
        id, dialog: true, interruptOnly: interruptOnly,
        onReady: { [weak self] in
          guard let self, self.inputID == token else { return }
          if !interruptOnly {
            self.listening = true
            if !UserDefaults.standard.bool(forKey: "noHaptics") {
              UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
            AudioServicesPlaySystemSound(1113)
          }
        }
      ) { [weak self] text in
        guard let self, self.active, self.inputID == token else { return }
        let words = Self.normal(text)
        if interruptOnly {
          if ["stopp", "stop", "ruhe", "percepta stopp"].contains(words)
            && !Self.normal(self.reply).contains(words)
          {
            self.stop(pause: words != "ruhe")
          }
          return
        }
        self.heard = text
        self.debounce?.cancel()
        if ["stopp", "stop", "ruhe"].contains(words) {
          self.stop(pause: words != "ruhe")
          return
        }
        self.debounce = Task { [weak self] in
          try? await Task.sleep(for: .milliseconds(1300))
          guard let self, self.ready(token) else { return }
          self.inputID = UUID()
          self.listening = false
          voice.stop()
          self.feedback()
          await self.execute(text)
        }
      }
    }
    try? await Task.sleep(for: .milliseconds(120))
    if interruptOnly {
      while ready(token) && voice.speaking { try? await Task.sleep(for: .milliseconds(70)) }
      if voice.listening == id { voice.stop() }
      task.cancel()
      return
    }
    while ready(token) && voice.listening == id { try? await Task.sleep(for: .milliseconds(180)) }
    guard ready(token), heard.isEmpty else { return }
    task.cancel()
    let info = voice.problem ?? "Sprachpause. Mit zwei Fingern kannst du erneut starten."
    voice.problem = nil
    stop(silent: true, pause: false)
    reply = info
    showing = true
    voice.speak(info, rate: book.data.rate, speaker: book.data.speaker)
  }
  func offer(video: Bool, duration: Int = 60) async {
    guard let access = call.server else {
      say("Livezugang fehlt. Foto lesen und Einkauf funktionieren lokal.")
      return
    }
    if video && !pages.isEmpty {
      say(
        "Lege private Seiten zur Seite. Sag erst Seiten löschen und dann Livehilfe. Noch werden keine Bilder übertragen."
      )
      return
    }
    let ticket = session
    busy = true
    await call.check(access)
    if ticket == session { busy = false }
    guard ticket == session else { return }
    guard !call.pending, call.seconds >= duration else {
      say(
        call.status
          + (call.seconds >= 15 && !call.pending
            ? " Sag zum Beispiel Livegespräch 15 Sekunden."
            : " Kein Start. Du kannst lokal weiterlesen."))
      return
    }
    step = .live(video, duration)
    let medium = video ? "Bild und Ton" : "Ton ohne Kamera"
    say(
      "OpenAI erhält bis zu \(duration) Sekunden \(medium). Das Zeitkonto bezahlt. Sag Live starten oder abbrechen.",
      clip: duration == 60 ? (video ? "confirmVideo" : "confirmAudio") : nil)
  }
  func startLive(_ video: Bool, _ duration: Int) {
    guard let server = call.server, !call.running, !call.pending, call.seconds >= duration else {
      say("Zeitkonto nicht verfügbar.")
      return
    }
    guard !simulate, !book.voice.needsApproval else { return }
    setup()
    session = UUID()
    current = nil
    speechTask?.cancel()
    debounce?.cancel()
    clearPicture()
    book.voice.stop()
    book.voice.inDialog = false
    book.last = ""
    step = .idle
    active = false
    showing = true
    listening = false
    heard = ""
    reply = ""
    call.begin(server, duration: duration, video: video)
  }
  static func normal(_ raw: String) -> String {
    raw.lowercased().trimmingCharacters(
      in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
    ).replacingOccurrences(of: "-", with: " ").split(whereSeparator: \.isWhitespace).joined(
      separator: " ")
  }
}
