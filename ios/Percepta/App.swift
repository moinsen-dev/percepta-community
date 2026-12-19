import AVFoundation
import SwiftUI

@main struct PerceptaApp: App {
  @State private var book: Book
  init() {
    #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("-perceptaUITest") {
        let test = Book(file: URL.temporaryDirectory.appending(path: UUID().uuidString))
        test.data.automatic = false
        test.dialog.simulate = true
        test.dialog.call.server = nil
        if ProcessInfo.processInfo.arguments.contains("memory") {
          test.data.trip.destination = "Gemeindehaus"
          test.data.trip.detail = "Nord"
          _ = test.remember([
            Note(place: "Gemeindehaus", text: "Klingel links", detail: "Nord", topic: "Eingang")
          ])
          test.last = ""
        }
        _book = State(initialValue: test)
        return
      }
    #endif
    _book = State(initialValue: Book())
  }
  @Environment(\.scenePhase) private var phase
  var body: some Scene {
    WindowGroup {
      Home()
        .environment(book)
        .tint(Color.accent)
        .task(id: book.data.notes.compactMap(\.until).min()) {
          guard let due = book.data.notes.compactMap(\.until).min() else { return }
          do {
            try await Task.sleep(for: .seconds(max(0, due.timeIntervalSinceNow)))
            book.purge()
          } catch {}
        }
        .onChange(of: phase) { _, value in
          if value == .active { book.purge() }
          if value == .background {
            if book.dialog.showing { book.dialog.stop(silent: true) }
            book.voice.stop()
            book.last = ""
          }
        }
        .onReceive(
          NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
        ) { note in
          if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            == AVAudioSession.InterruptionType.began.rawValue
          {
            if book.dialog.showing { book.dialog.stop(silent: true) } else { book.voice.stop() }
          }
        }
    }
  }
}

extension Color {
  static let accent = Color(
    UIColor { trait in
      trait.userInterfaceStyle == .dark
        ? UIColor(red: 0.41, green: 0.91, blue: 0.78, alpha: 1)
        : UIColor(red: 0, green: 0.36, blue: 0.31, alpha: 1)
    })
}
struct Home: View {
  @Environment(Book.self) private var book
  @Environment(\.scenePhase) private var phase
  @Environment(\.dynamicTypeSize) private var size
  @State private var path: [Page] = []
  @AppStorage("introOff") var introOff = false
  @AppStorage("liveConsent4") var granted = false
  @State var welcomed = false
  func greet() {
    guard phase == .active else { return }
    if LaunchSpeech.shared.pending {
      LaunchSpeech.shared.pending = false
      welcomed = true
      if !book.dialog.active && !book.dialog.call.running { book.dialog.open() }
      return
    }
    guard !welcomed else { return }
    welcomed = true
    guard !ProcessInfo.processInfo.arguments.contains("-perceptaUITest"),
      ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
      NSClassFromString("XCTestCase") == nil, !introOff
    else { return }
    book.voice.speak(
      "Percepta. Tippe mit zwei Fingern, mit VoiceOver zweimal, um mit GPT Live zu sprechen.",
      rate: 0.48, speaker: book.data.speaker, prompt: granted ? "ready" : "intro")

  }
  enum Page: Hashable { case trip, daily, read, notes, alerts, audio, live, list, transfer }
  var body: some View {
    @Bindable var dialog = book.dialog
    NavigationStack(path: $path) {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          (size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout()))
          {
            HStack {
              Image(systemName: "circle.hexagongrid.fill").foregroundStyle(Color.accent)
              Text("Percepta").font(.title2.bold())
            }
            if !size.isAccessibilitySize { Spacer() }
            NavigationLink(value: Page.audio) {
              Label("Einstellungen", systemImage: "slider.horizontal.3").font(.subheadline).frame(
                minHeight: 48)
            }.accessibilityLabel("Stimme und Anzeige")
          }
          if !book.data.trip.destination.isEmpty {
            Button {
              path.append(.trip)
            } label: {
              Label(
                "Fortsetzen · \(book.data.trip.title)", systemImage: "arrow.turn.down.right"
              )
              .font(.headline).frame(minHeight: 48)
            }
          }
          Button {
            dialog.open()
          } label: {
            Label("Mit Percepta sprechen", systemImage: "waveform").font(.title2.bold()).frame(
              maxWidth: .infinity, minHeight: 62)
          }.buttonStyle(.borderedProminent).foregroundStyle(Color(uiColor: .systemBackground))
            .accessibilityHint("Auch mit zwei Fingern doppeltippen.")
          Text(
            "Du sprichst direkt mit GPT Live. Alternativ zum Knopf mit zwei Fingern tippen, mit VoiceOver zweimal. Die Geste beendet auch das Gespräch."
          ).font(.subheadline)
          NavigationLink(value: Page.live) {
            Label("Gespräch und Zeitkonto", systemImage: "clock").font(.headline).frame(
              minHeight: 46)
          }
          Text("Was möchtest du tun?").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
          Tile(
            title: "Unterwegs", detail: "Reise und Orientierung", icon: "location.north.fill",
            page: .trip, prominent: false)
          Tile(
            title: "Alltag", detail: "Einkauf, Post und mehr", icon: "basket.fill", page: .daily,
            prominent: false)
          Tile(
            title: "Vorlesen", detail: "Kamera oder Foto", icon: "text.viewfinder", page: .read,
            prominent: false)
          VStack(spacing: 0) {
            Row("Orte und Notizen", "bookmark", .notes, accessory: true)
            Divider()
            Row("Zeitpläne und Erinnerungen", "bell", .alerts, accessory: true)

          }.padding(.horizontal).background(
            Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
          Label("Kamera aus · Lesen funktioniert lokal.", systemImage: "lock")
            .foregroundStyle(.primary).font(.subheadline)
        }.padding(.horizontal, 20).padding(.bottom)
      }
      .background(Color(uiColor: .systemGroupedBackground))
      .navigationTitle("Start").navigationBarTitleDisplayMode(.inline)
      .toolbar(.hidden, for: .navigationBar)
      .navigationDestination(for: Page.self) { page in
        switch page {
        case .trip: TripScreen()
        case .daily: DailyScreen()
        case .list: Shopping()
        case .notes: Notes()
        case .alerts: Alarms()
        case .audio: SettingsScreen()
        case .read: Reader(shopping: path.dropLast().last == .list)
        case .live: LiveScreen()
        case .transfer: MemoryTransfer()
        }
      }
    }
    .background { if !dialog.showing { TwoFinger { dialog.open() } } }
    .accessibilityAction(.magicTap) { dialog.open() }
    .fullScreenCover(
      isPresented: $dialog.showing,
      onDismiss: {
        if let page = dialog.requestedPage {
          dialog.requestedPage = nil
          path = [page]
        }
      }
    ) { VoiceScreen() }
    .onAppear {
      dialog.setup()

      greet()
    }
    .onChange(of: phase) { _, _ in greet() }
    .onReceive(NotificationCenter.default.publisher(for: LaunchSpeech.requested)) { _ in greet() }
    .safeAreaInset(edge: .bottom) {
      if path.last != .live
        && (!book.last.isEmpty || book.voice.listening != nil || book.processing)
      {
        HStack {
          Button {
            book.say(book.last, force: true)
          } label: {
            Label("Letzte Ansage", systemImage: "arrow.counterclockwise").frame(minHeight: 44)
          }.disabled(book.last.isEmpty)
          Spacer()
          Button {
            book.voice.stopID = UUID()
            book.voice.stop(announce: true)
            book.last = ""
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
          } label: {
            Label("Stopp", systemImage: "stop.fill").frame(minHeight: 44)
          }.tint(.red)
        }.font(.headline).padding(.horizontal).background(.bar)
      }
    }
    .overlay {
      if phase != .active {
        Color(uiColor: .systemBackground).ignoresSafeArea().overlay(
          Text("Percepta").font(.title.bold()))
      }
    }
    .alert(
      "Hinweis",
      isPresented: Binding(
        get: { book.error != nil || book.voice.problem != nil },
        set: { _ in
          book.error = nil
          book.voice.problem = nil
        })
    ) {
      if book.voice.needsApproval {
        Button("Audioausgabe erlauben") { book.voice.needsApproval = false }
        Button("Stumm bleiben", role: .cancel) {}
      } else {
        Button("OK") {}
      }
    } message: {
      Text(book.error ?? book.voice.problem ?? "")
    }
    .onChange(of: path) { _, path in
      if !path.contains(.list) {
        book.shoppingPlaceID = nil
        book.overrideShopping = false
      }
      book.voice.stop()
      book.last = ""
    }
  }
}
struct Tile: View {
  let title: String, detail: String, icon: String
  let page: Home.Page
  let prominent: Bool
  var body: some View {
    NavigationLink(value: page) {
      HStack(spacing: 16) {
        Image(systemName: icon).font(.title).frame(width: 36)
        VStack(alignment: .leading, spacing: 4) {
          Text(title).font(.title2.bold())
          Text(detail).font(.body)
        }
        Spacer(minLength: 0)
        Image(systemName: "chevron.right").font(.headline)
      }.padding(20).frame(minHeight: 106)
        .foregroundStyle(prominent ? Color.white : .primary)
        .background(
          prominent
            ? Color(red: 0.01, green: 0.32, blue: 0.28)
            : Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
    }.buttonStyle(.plain)
  }
}
struct Row: View {
  let title: String, symbol: String, page: Home.Page
  var accessory = false
  init(_ title: String, _ symbol: String, _ page: Home.Page, accessory: Bool = false) {
    self.accessory = accessory
    self.title = title
    self.symbol = symbol
    self.page = page
  }
  var body: some View {
    NavigationLink(value: page) {
      HStack {
        Label(title, systemImage: symbol).frame(
          maxWidth: .infinity, minHeight: 54, alignment: .leading)
        if accessory {
          Image(systemName: "chevron.right").font(.footnote.bold()).accessibilityHidden(true)
        }
      }
    }
  }
}
struct DailyScreen: View {
  @Environment(Book.self) var book
  @State private var question = ""
  var body: some View {
    List {
      Section {
        Row("Einkaufsliste", "basket", .list)
        Row("Etikett, Karte oder Brief lesen", "text.viewfinder", .read)
        Row("Zeitpläne", "bell", .alerts)
        Row("Orte und Notizen", "bookmark", .notes)
      }
      Section("Jemanden fragen") {
        Entry("Deine Frage", $question)
        Button("Frage laut vorlesen") { book.say(question, force: true) }.disabled(
          question.cleaned.isEmpty)
        Text("Tippen übernimmt den Satz ins Feld. Erst Vorlesen spricht ihn aus.")
        ForEach(
          ["Wo ist der Eingang?", "Wo finde ich die Toilette?", "Welche Linie ist das?"], id: \.self
        ) { phrase in
          Button(phrase) { question = phrase }
        }
      }
    }.navigationTitle("Alltag")
  }
}
struct SettingsScreen: View {
  @AppStorage("introOff") var introOff = false
  @Environment(Book.self) var book
  var body: some View {
    @Bindable var book = book
    Form {
      Section("Dein Gespräch") {
        NavigationLink(value: Home.Page.live) {
          Label("GPT Live · Stimme und Zeitkonto", systemImage: "waveform")
        }
        Toggle("Ansage beim Öffnen der App", isOn: Binding(get: { !introOff }, set: { introOff = !$0 }))
      }
      Section("Außerhalb des Gesprächs") {
        Toggle("Hinweise vorlesen", isOn: $book.data.automatic)
        Toggle("Lautsprecher bevorzugen", isOn: $book.data.speaker)
        Text(
          "Außerhalb des Gesprächs liest die iPhone-Stimme Texte vor. Andere Personen können den Lautsprecher hören."
        )
        .font(.footnote)
        VStack(alignment: .leading) {
          Text("Lokales Sprechtempo")
          Slider(value: $book.data.rate, in: 0.32...0.6) { Text("Sprechtempo") }
          HStack {
            Text("Langsam")
            Spacer()
            Text("Schnell")
          }.font(.subheadline)
        }
      }
      Toggle("Kurze Einkaufshinweise", isOn: $book.data.quiet)
      Toggle("Lesetext vergrößern", isOn: $book.data.large)
      Text(
        "Das Mikrofon neben einem Eingabefeld startet das lokale Diktat. Erneut tippen zum Beenden. Im GPT-Gespräch werden angefragte Daten an OpenAI übermittelt."
      )
    }.navigationTitle("Stimme und Anzeige").onDisappear { book.save() }
  }
}
