import AVFoundation
import Speech
import SwiftUI

@MainActor @Observable final class Voice: NSObject, AVSpeechSynthesizerDelegate {
  private let synthesizer = AVSpeechSynthesizer()
  private let engine = AVAudioEngine()
  private var task: SFSpeechRecognitionTask?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var installed = false
  private var generation = UUID()
  var listening: UUID?
  var stopID = UUID()
  var problem: String?
  override init() {
    super.init()
    synthesizer.delegate = self
    NotificationCenter.default.addObserver(
      self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification,
      object: nil)
  }
  @objc nonisolated private func routeChanged(_ notification: Notification) {
    guard
      notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
        == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
    else { return }
    Task { @MainActor in
      self.stop()
      self.problem = "Audiogerät getrennt. Bitte die Ausgabe prüfen und erneut vorlesen lassen."
    }
  }
  nonisolated func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
  ) {
    Task { @MainActor in
      if !self.synthesizer.isSpeaking && self.listening == nil {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      }
    }
  }
  func interruptForMemoryChange() {
    if listening != nil || synthesizer.isSpeaking || synthesizer.isPaused {
      stop()
    }
  }
  func stop(announce: Bool = false) {
    generation = UUID()
    synthesizer.stopSpeaking(at: .immediate)
    if announce && UIAccessibility.isVoiceOverRunning {
      UIAccessibility.post(notification: .announcement, argument: "Stopp")
    }
    if installed {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
      installed = false
    }
    request?.endAudio()
    request = nil
    task?.cancel()
    task = nil
    listening = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }
  func speak(_ text: String, rate: Float, speaker: Bool) {
    if listening != nil { stop() }
    synthesizer.stopSpeaking(at: .immediate)
    if UIAccessibility.isVoiceOverRunning {
      UIAccessibility.post(notification: .announcement, argument: text)
      return
    }
    let audio = AVAudioSession.sharedInstance()
    do {
      if speaker {
        try audio.setCategory(
          .playAndRecord, mode: .default, options: [.defaultToSpeaker, .duckOthers])
        try audio.setActive(true)
        try audio.overrideOutputAudioPort(.speaker)
      } else {
        try audio.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try audio.setActive(true)
      }
    } catch {
      problem = "Audioausgabe nicht verfügbar. Bitte Ausgabegerät prüfen."
      return
    }
    let line = AVSpeechUtterance(string: text)
    line.voice = AVSpeechSynthesisVoice(language: "de-DE")
    line.rate = rate
    synthesizer.speak(line)
  }
  func dictate(_ id: UUID, set: @escaping (String) -> Void) async {
    if listening == id {
      stop()
      return
    }
    stop()
    let current = generation
    listening = id
    let accepted = await AVAudioApplication.requestRecordPermission()
    let status = await withCheckedContinuation { continuation in
      SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
    }
    guard generation == current else { return }
    guard accepted, status == .authorized,
      let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE")),
      recognizer.supportsOnDeviceRecognition, recognizer.isAvailable
    else {
      stop()
      problem =
        "Lokales deutsches Diktat nicht verfügbar. Bitte Rechte und Sprachdateien prüfen oder tippen."
      return
    }
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(
        .playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .duckOthers])
      try session.setActive(true)
      let input = engine.inputNode
      let format = input.outputFormat(forBus: 0)
      guard format.sampleRate > 0 && format.channelCount > 0 else {
        throw CocoaError(.featureUnsupported)
      }
      let req = SFSpeechAudioBufferRecognitionRequest()
      req.requiresOnDeviceRecognition = true
      req.shouldReportPartialResults = true
      request = req
      input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in req.append(buffer)
      }
      installed = true
      task = recognizer.recognitionTask(with: req) { result, error in
        let words = result?.bestTranscription.formattedString
        let done = result?.isFinal == true || error != nil
        Task { @MainActor in
          guard current == self.generation else { return }
          if let words { set(words) }
          if done {
            self.stop()
            if error != nil && words == nil {
              self.problem = "Diktat beendet. Bitte Eingabe prüfen."
            }
          }
        }
      }
      try engine.start()
      try await Task.sleep(for: .seconds(25))
      if current == generation { stop() }
    } catch {
      if current == generation {
        stop()
        problem = "Mikrofon nicht verfügbar. Bitte tippen."
      }
    }
  }
}

struct Entry: View {
  @Environment(Book.self) private var book
  let label: String
  @Binding var text: String
  @State private var key = UUID()
  init(_ label: String, _ text: Binding<String>) {
    self.label = label
    _text = text
  }
  var body: some View {
    let active = book.voice.listening == key
    HStack {
      TextField(label, text: $text, axis: .vertical)
        .accessibilityLabel(label)
        .frame(minHeight: 48)
      Button {
        Task { await book.voice.dictate(key) { text = $0 } }
      } label: {
        Image(systemName: active ? "stop.circle.fill" : "mic.circle.fill")
          .font(.largeTitle).frame(minWidth: 48, minHeight: 48)
      }
      .buttonStyle(.borderless)
      .foregroundStyle(active ? Color.red : Color.accentColor)
      .accessibilityLabel(active ? "Diktat beenden" : "\(label) diktieren")
    }
    .onDisappear { if book.voice.listening == key { book.voice.stop() } }
  }
}
