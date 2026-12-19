import SwiftUI
import UserNotifications

struct Shopping: View {
  @Environment(Book.self) var book
  @FocusState private var entering: Bool
  @State private var input = ""
  var body: some View {
    @Bindable var book = book
    List {
      if !book.data.places.isEmpty {
        Section("Einkaufsort") {
          Picker("Ort", selection: $book.shoppingPlaceID) {
            Text(
              book.data.trip.paused || book.data.trip.placeID == nil
                ? "Kein Ort" : "Reiseziel · " + book.data.trip.title
            ).tag(nil as UUID?)
            ForEach(book.data.places) { place in Text(place.title).tag(Optional(place.id)) }
          }.onChange(of: book.shoppingPlaceID) { _, _ in book.overrideShopping = false }
          if let id = book.activeShop {
            if book.shoppingFocus != .normal { Text(book.shoppingFocus.rawValue) }
            Toggle("Für diesen Einkauf ohne Vorgaben", isOn: $book.overrideShopping)
            Button("Was weißt du über diesen Ort?") {
              book.say(book.data.briefing(at: id, now: .now), force: true)
            }
          }
        }
      }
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
