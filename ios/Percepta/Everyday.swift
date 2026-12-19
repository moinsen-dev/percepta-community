import SwiftUI
import UserNotifications

struct Shopping: View {
  @Environment(Book.self) var book
  @FocusState private var entering: Bool
  @State private var input = ""
  var body: some View {
    @Bindable var book = book
    List {
      Section("Artikel mit Komma trennen") {
        Entry("Artikel", $input).focused($entering)
        Button("Hinzufügen") {
          book.voice.stop()
          book.changeList("Hinzugefügt") { $0.add(input) }
          entering = false
          input = ""
        }.disabled(input.cleaned.isEmpty)
        Button("Letzte Änderung zurücknehmen") {
          if let items = book.undo {
            book.data.items = items
            book.undo = nil
            book.update("Zurückgenommen")
          }
        }.disabled(book.undo == nil)
      }
      Section {
        ForEach(book.data.items) { item in
          Button {
            guard let idx = book.data.items.firstIndex(where: { $0.id == item.id }) else { return }
            book.changeList(item.done ? "Wieder offen" : "Erledigt") { $0.items[idx].done.toggle() }
          } label: {
            Label(item.name, systemImage: item.done ? "checkmark.circle.fill" : "circle")
              .strikethrough(item.done).frame(minHeight: 44)
          }.accessibilityValue(item.done ? "Erledigt" : "Offen")
            .accessibilityAction(named: "Entfernen") { remove(item) }
            .swipeActions { Button("Entfernen", role: .destructive) { remove(item) } }
        }
      } header: {
        Text("Alle Artikel · offen \(book.data.items.filter { !$0.done }.count)")
      }
      Section {
        Button("Offene Liste vorlesen") {
          let names = book.data.items.filter { !$0.done }.map(\.name)
          book.say(names.isEmpty ? "Alles erledigt" : names.joined(separator: ", "), force: true)
        }
        Row("Preis oder Packung lesen", "text.viewfinder", .read)
        Button("Erledigte Artikel entfernen") {
          book.changeList("Entfernt") { $0.items.removeAll(where: \.done) }
        }
      }
    }.navigationTitle("Einkaufsliste")
  }
  private func remove(_ item: Item) {
    book.changeList("Entfernt") { $0.items.removeAll { $0.id == item.id } }
  }
}

struct Notes: View {
  @Environment(Book.self) var book
  @State private var place = ""
  @State private var text = ""
  @State private var expires = false
  @State private var date = Date.now.addingTimeInterval(86400)
  @State private var editing: UUID?
  @State private var filter = ""
  @State private var deleting: Note?
  var body: some View {
    Form {
      Section(editing == nil ? "Neue eigene Angabe" : "Angabe ändern") {
        Entry("Ort oder Thema", $place)
        Entry("Was soll ich behalten?", $text)
        Toggle("Nach Ablauf automatisch löschen", isOn: $expires)
        if expires { DatePicker("Gültig bis", selection: $date, in: Date.now...) }
        Button("Speichern") {
          let n = Note(
            id: editing ?? UUID(), place: place.cleaned, text: text.cleaned,
            until: expires ? date : nil)
          book.data.notes.removeAll { $0.id == n.id }
          book.data.notes.insert(n, at: 0)
          book.update("Angabe gespeichert")
          reset()
        }.disabled(place.cleaned.isEmpty || text.cleaned.isEmpty || (expires && date <= .now))
        if editing != nil { Button("Abbrechen") { reset() } }
      }
      Section("Eigene Angaben") {
        Entry("Suchen", $filter)
        TimelineView(.periodic(from: .now, by: 30)) { tick in
          ForEach(
            book.data.notes.filter { note in
              (note.until ?? .distantFuture) > tick.date
                && (filter.isEmpty
                  || "\(note.place) \(note.text)".localizedStandardContains(filter))
            }
          ) { note in
            VStack(alignment: .leading, spacing: 10) {
              Text(note.place).font(.headline)
              Text(note.text)
              Text("Von dir · \(note.created.formatted())").font(.footnote)
              if let end = note.until { Text("Bis \(end.formatted())") }
              Button("Anhören") { book.say(note.text, force: true) }
              Button("Ändern") {
                editing = note.id
                place = note.place
                text = note.text
                expires = note.until != nil
                date = note.until ?? .now.addingTimeInterval(86400)
                book.say("Oben im Formular bearbeiten")
              }
              Button("Vergessen", role: .destructive) { deleting = note }
            }.buttonStyle(.borderless)
          }
        }
      }
    }.navigationTitle("Orte und Notizen")
      .onAppear {
        book.purge()
        place = book.data.trip.destination
      }
      .alert(
        "Diese Angabe löschen?",
        isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
        presenting: deleting
      ) { note in
        Button("Löschen", role: .destructive) {
          if editing == note.id { reset() }
          book.data.notes.removeAll { $0.id == note.id }
          book.update("Angabe gelöscht")
        }
        Button("Abbrechen", role: .cancel) {}
      } message: {
        Text($0.text)
      }
  }
  func reset() {
    editing = nil
    text = ""
    place = ""
    expires = false
    filter = ""
  }
}

struct Alarms: View {
  @Environment(Book.self) var book
  @State private var title = ""
  @State private var time = Date.now.addingTimeInterval(900)
  @State private var daily = false
  @State private var travel = false
  @State private var saving = false
  @State private var denied = false
  var body: some View {
    Form {
      if denied {
        Text("Mitteilungen sind ausgeschaltet. Du erhältst keinen Hinweis.")
        Link("Einstellungen öffnen", destination: URL(string: UIApplication.openSettingsURLString)!)
      }
      Section("Neue Erinnerung") {
        Entry("Woran erinnern?", $title)
        DatePicker(
          "Uhrzeit", selection: $time,
          displayedComponents: daily ? [.hourAndMinute] : [.date, .hourAndMinute])
        if !travel { Toggle("Täglich", isOn: $daily) }
        if !daily && !book.data.trip.destination.isEmpty {
          Toggle("Nur für diese Reise", isOn: $travel)
        }
        Button("Erinnerung anlegen") {
          saving = true
          Task {
            await book.schedule(
              Alarm(text: title.cleaned, date: time, daily: daily, journey: travel))
            if book.error == nil { title = "" }
            saving = false
          }
        }.disabled(title.cleaned.isEmpty || saving)
        Text(
          "Der Hinweis kommt zur gewählten Zeit. Er kennt deinen Halt nicht und sendet nichts ans Fahrpersonal. Auf dem Sperrbildschirm bleibt der Inhalt verborgen."
        ).font(.footnote)
      }
      Section("Gespeichert") {
        if book.data.alarms.isEmpty { Text("Noch keine Erinnerungen gespeichert.") }
        ForEach(book.data.alarms) { alarm in
          VStack(alignment: .leading, spacing: 12) {
            Text(alarm.text).font(.headline)
            Text(
              alarm.daily
                ? "Täglich um \(alarm.date.formatted(date:.omitted,time:.shortened))"
                : alarm.date.formatted())
            if alarm.journey { Text("Bis zum Reiseende") }
            Button("In 10 Minuten erneut erinnern") {
              Task { await book.schedule(alarm, later: true) }
            }
            Button("Löschen", role: .destructive) {
              book.cancel(alarm)
              book.say("Gelöscht")
            }
          }.buttonStyle(.borderless)
        }
      }
    }.navigationTitle("Zeitpläne")
      .task {
        denied =
          await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
          == .denied
      }
  }
}
