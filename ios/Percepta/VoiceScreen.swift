import AppIntents
import SwiftUI

@MainActor final class LaunchSpeech {
  static let shared = LaunchSpeech()
  static let requested = Notification.Name("percepta.speak")
  var pending = false
}
struct SpeakIntent: AppIntent {
  static var title: LocalizedStringResource = "Gespräch starten"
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
      phrases: ["Sprich mit \(.applicationName)", "Starte ein Gespräch in \(.applicationName)"],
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
  var body: some View {
    let d = book.dialog
    let call = d.call
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        Label("Percepta · GPT Live", systemImage: "waveform").font(.title2.bold())
        Text(
          d.consent
            ? "Deine Freigabe"
            : d.busy
              ? "Zeitkonto prüfen …"
              : call.running ? call.status : d.simulate ? "Gespräch" : "Mikrofon aus"
        ).font(.largeTitle.bold())
        if d.consent {
          Text(Conversation.disclosure).font(.title3)
          Text("Dazu gehören zum Beispiel deine angefragte Einkaufsliste oder Ortsnotiz. Die Zustimmung kannst du unter „Gespräch und Zeitkonto“ widerrufen.")
          Button { d.accept() } label: {
            Text("Zustimmen und sprechen").font(.headline)
              .frame(maxWidth: .infinity, minHeight: 48)
          }.buttonStyle(.borderedProminent).foregroundStyle(Color(uiColor: .systemBackground))
        } else if call.running || d.simulate {
          if call.connected {
            Label("Mikrofon an", systemImage: "mic.fill").font(.headline)
          }
          Label(
            call.video ? "Kamera an · Ton und Bild" : "Kamera aus",
            systemImage: call.video ? "video.fill" : "video.slash")
          if call.video {
            Button("Kamera ausschalten") {
              call.cameraOff()
              d.pending = nil
              call.send("Kamera ausgeschaltet. Alte Bilder nicht mehr verwenden.", quiet: true)
            }
          }
          if !call.video { Text("Für ein Bild frag mich nach der Kamera und bestätige die Freigabe.") }
          Text("Sag „Stopp“ zum Beenden oder tippe mit zwei Fingern einmal, mit VoiceOver zweimal.")
          if !call.requestText.isEmpty { Text(call.requestText).foregroundStyle(.secondary) }
          if call.actionInProgress { ProgressView("App prüft deine Anfrage") }
          if !d.reply.isEmpty {
            Text("Rückmeldung der App").font(.headline)
            Text(d.reply).font(.title3)
          }
          Text(call.caption).font(.title3)
        } else {
          Text(d.reply).font(.title2)
        }
      }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
    }.safeAreaInset(edge: .bottom) {
      Button {
        d.stop()
      } label: {
        Label(
          d.consent ? "Abbrechen" : call.running || d.busy || d.simulate ? "Stopp" : "Schließen",
          systemImage: "stop.fill"
        ).font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 54)
      }
      .buttonStyle(.borderedProminent).tint(Color(red: 0.68, green: 0.05, blue: 0.1))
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
  @AppStorage("liveSeconds") var seconds = 120
  @AppStorage("liveConsent4") var granted = false
  @AppStorage("liveVoice") var voice = "nuri"
  var body: some View {
    let d = book.dialog
    let call = d.call
    Form {
      Section("GPT Live 1.2 · Gespräch") {
        Text(
          "Beim Gespräch erhält OpenAI Ton und angefragte App-Daten. Die Kamera startet ausgeschaltet. Nach höchstens zwei Minuten endet das Gespräch automatisch. Keine privaten Briefe zeigen. Keine Verkehrsfreigaben."
        )
        Button("Hörprobe mit Nuri abspielen") { book.preview("testA") }.frame(minHeight: 44)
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
          Text("Serveradresse").font(.headline)
          TextField("HTTPS-Adresse", text: $address).textInputAutocapitalization(.never)
            .autocorrectionDisabled()
          Text("Zugangscode").font(.headline)
          SecureField("Code eingeben", text: $pass)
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
          if granted { Button("Gesprächsfreigabe widerrufen") { granted = false } }
          Picker("Höchstdauer", selection: $seconds) {
            ForEach([15, 30, 60, 120], id: \.self) { Text("\($0) Sekunden") }
          }
          Button("Mit Percepta sprechen") { d.open() }.disabled(
            call.pending || call.seconds < 15 || book.voice.needsApproval)
        }
      }
    }.navigationTitle("Gespräch und Zeitkonto").task {
      if let access = call.server { await call.check(access) }
    }
  }
}
extension Book {
  func preview(_ clip: String) {
    voice.speak(
      "Die Hörprobe ist nicht verfügbar.", rate: 0.48, speaker: data.speaker, prompt: clip)
  }
}
