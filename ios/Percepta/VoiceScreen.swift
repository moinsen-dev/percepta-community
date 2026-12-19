import AppIntents
import SwiftUI

@MainActor final class LaunchSpeech {
  static let shared = LaunchSpeech()
  static let requested = Notification.Name("percepta.speak")
  var pending = false
}
struct SpeakIntent: AppIntent {
  static var title: LocalizedStringResource = "Sprachmodus starten"
  static var openAppWhenRun = true
  @MainActor func perform() async throws -> some IntentResult {
    LaunchSpeech.shared.pending = true
    NotificationCenter.default.post(name: LaunchSpeech.requested, object: nil)
    return .result()
  }
}
struct SpeechShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: SpeakIntent(),
      phrases: ["Sprich mit \(.applicationName)", "Starte Sprachmodus in \(.applicationName)"],
      shortTitle: "Mit Percepta sprechen", systemImageName: "waveform")
  }
}
struct TwoFinger: UIViewRepresentable {
  let action: () -> Void
  final class Listener: UIView {
    var action: (() -> Void)?
    lazy var recognizer: UITapGestureRecognizer = {
      let r = UITapGestureRecognizer(target: self, action: #selector(trigger))
      r.numberOfTouchesRequired = 2
      r.cancelsTouchesInView = true
      return r
    }()
    override func didMoveToWindow() {
      recognizer.view?.removeGestureRecognizer(recognizer)
      window?.addGestureRecognizer(recognizer)
    }
    @objc func trigger() { if !UIAccessibility.isVoiceOverRunning { action?() } }
  }
  func makeUIView(context: Context) -> Listener { Listener() }
  func updateUIView(_ uiView: Listener, context: Context) { uiView.action = action }
}
struct VoiceScreen: View {
  @Environment(Book.self) var book
  @Environment(\.scenePhase) var phase
  @State var input = ""
  var body: some View {
    let d = book.dialog
    let call = d.call
    ScrollView {
      VStack(alignment: .leading, spacing: 22) {
        Label(call.running ? "GPT Live 1.2" : "Percepta", systemImage: "waveform").font(
          .title2.bold())
        Text(
          call.running
            ? call.status
            : d.busy
              ? "Bitte warten …"
              : d.listening ? "Ich höre zu" : d.active ? "Sprachmodus" : "Mikrofon aus"
        ).font(.largeTitle.bold())
        if call.running {
          Text(call.video ? "Kamera und Mikrofon · OpenAI" : "Nur Mikrofon · OpenAI")
          Text(
            "Sag „Live beenden“ oder tippe mit zwei Fingern. „Percepta lokal“ führt zum Sprachmodus."
          )
          Text(call.caption)
        } else {
          if d.active && !d.listening && !d.busy {
            Text("Bitte nach dem Ton sprechen.").font(.headline)
          }
          if !d.heard.isEmpty { Text(d.heard).foregroundStyle(.secondary) }
          Text(d.reply).font(book.data.large ? .largeTitle : .title2)
          Text(d.source).font(.subheadline)
          if d.active {
            Button("Ansage wiederholen") { d.say(d.reply, from: d.source, clip: d.prompt) }
              .buttonStyle(
                .bordered)
          } else {
            Button("Mit Percepta sprechen") { d.open() }.buttonStyle(.borderedProminent)
              .foregroundStyle(Color(uiColor: .systemBackground))
          }
          DisclosureGroup("Befehl tippen") {
            TextField("Befehl", text: $input).textFieldStyle(.roundedBorder)
            Button("Ausführen") {
              let value = input
              input = ""
              d.speechTask?.cancel()
              d.debounce?.cancel()
              d.inputID = UUID()
              d.listening = false
              book.voice.stop()
              Task { await d.execute(value) }
            }.disabled(input.cleaned.isEmpty || d.busy)
          }
        }
      }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
    }.safeAreaInset(edge: .bottom) {
      Button {
        d.stop(silent: !call.running && !d.active, pause: call.running || d.active)
      } label: {
        Label(d.active || call.running ? "Stopp" : "Schließen", systemImage: "stop.fill").font(
          .title2.bold()
        ).frame(maxWidth: .infinity, minHeight: 54)
      }.buttonStyle(.borderedProminent).tint(Color(red: 0.68, green: 0.05, blue: 0.1))
        .foregroundStyle(.white).padding().background(.bar)
    }.background(TwoFinger { d.open() }).interactiveDismissDisabled().accessibilityAction(.magicTap)
    { d.open() }
    .overlay { if phase != .active { Color(uiColor: .systemBackground).ignoresSafeArea() } }
  }
}
struct LiveScreen: View {
  @Environment(Book.self) var book
  @State var address = ""
  @State var pass = ""
  @State var video = false
  @State var seconds = 60
  @State var confirm = false
  @AppStorage("liveVoice") var voice = "nuri"
  var body: some View {
    let d = book.dialog
    let call = d.call
    Form {
      Section("GPT Live 1.2") {
        Text(
          "Erst „Live starten“ reserviert Zeit. OpenAI erhält Ton und auf Wunsch Kamerabilder. Keine privaten Briefe zeigen. Keine Verkehrsfreigaben."
        )
        Button("GPT Live · Aufnahme mit Nuri") { book.preview("testA") }
        Picker("Live-Stimme", selection: $voice) {
          Text("Nuri").tag("nuri")
          Text("Juni").tag("juni")
          Text("Flitz").tag("flitz")
        }
      }
      if call.server == nil {
        Section("Zugang für diese Nutzung") {
          Text(
            "Die Testleitung stellt Adresse und Code bereit. Ohne Zugang bleibt die lokale Hilfe verfügbar."
          )
          TextField("HTTPS-Adresse", text: $address).textInputAutocapitalization(.never)
            .autocorrectionDisabled()
          SecureField("Zugangscode", text: $pass)
          Button("Zugang kostenlos prüfen") {
            if let access = Access(address, pass) {
              call.server = access
              pass = ""
              Task { await call.check(access) }
            } else {
              call.status = "Adresse oder Zugangscode ungültig."
            }
          }.disabled(address.cleaned.isEmpty || pass.isEmpty)
        }
      }
      Section("Zeitkonto") {
        Text(call.status.isEmpty ? "Noch kein Zugang geprüft." : call.status)
        if let access = call.server {
          Button("Guthaben prüfen") { Task { await call.check(access) } }
          if Access.provisioned == nil {
            Button("Zugang wechseln") {
              call.server = nil
              call.seconds = 0
              call.status = ""
            }
          }
          Toggle("Kamera dazuschalten", isOn: $video)
          Picker("Höchstdauer", selection: $seconds) {
            ForEach([15, 30, 60, 120], id: \.self) { Text("\($0) Sekunden") }
          }
          Button("Livegespräch vorbereiten") { confirm = true }.disabled(
            call.pending || call.seconds < seconds || book.voice.needsApproval)
        }
      }
    }.navigationTitle("Livehilfe").task { if let access = call.server { await call.check(access) } }
      .alert("Mit OpenAI verbinden?", isPresented: $confirm) {
        Button("Live starten") { d.startLive(video, seconds) }
        Button("Abbrechen", role: .cancel) {}
      } message: {
        Text(
          "Bis zu \(seconds) Sekunden \(video ? "Bild und Ton":"Ton ohne Kamera") über dein Zeitkonto. Zwei Finger zum Stoppen."
        )
      }
  }
}
extension Book {
  func preview(_ clip: String) {
    voice.speak(
      "Die Hörprobe ist nicht verfügbar.", rate: 0.48, speaker: data.speaker, prompt: clip)
  }
}
