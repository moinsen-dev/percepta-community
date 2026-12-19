import SwiftUI

struct Notes: View {
  @Environment(Book.self) var book
  @State private var search = ""
  var body: some View {
    List {
      Section {
        NavigationLink("Neue Erinnerung") {
          MemoryEditor(
            draft: Note(place: book.data.trip.destination, text: "", detail: book.data.trip.detail))
        }
        NavigationLink("Gerätewechsel") { MemoryTransfer() }
        LabeledContent("Suche") {
          Entry("Suchen", $search).accessibilityHint("Nach Ort, Absender oder Text suchen")
        }
      }
      if book.data.notes.isEmpty {
        Text("Du bestimmst, was bleibt. Kamerabilder werden hier nie gespeichert.")
      }
      ForEach(book.data.places) { place in
        let entries = book.data.notes.filter { $0.placeID == place.id && $0.valid(.now) }
        let shown = entries.filter {
          search.isEmpty
            || [place.title, $0.text, $0.topic ?? "", $0.sender ?? ""].joined(separator: " ")
              .localizedStandardContains(search)
        }
        if !shown.isEmpty {
          Section(place.title) {
            Button("Was weißt du über diesen Ort?") {
              book.say(
                book.data.briefing(
                  at: place.id, now: .now,
                  plan: book.data.trip.placeID == place.id ? book.data.trip.via : ""), force: true)
            }
            NavigationLink("Vergiss diesen Ort") { ForgetPlace(place: place) }
            ForEach(shown) { n in
              NavigationLink {
                MemoryDetail(note: n)
              } label: {
                VStack(alignment: .leading, spacing: 6) {
                  if let subject = n.topic { Text(subject).font(.callout) }
                  Text(n.text).font(.headline)
                  Text(n.origin.external ? "Öffentlich · lokal erfasst" : "Privat")
                  Text(n.origin == .community ? "Unbestätigt · " + n.why : n.why).font(.callout)
                }
              }
            }

          }
        }
      }
    }.navigationTitle("Orte und Notizen")
      .onAppear { book.purge() }
  }
}
struct MemoryDetail: View {
  @Environment(Book.self) var book
  @Environment(\.dismiss) var dismiss
  let note: Note
  @State private var deleting = false
  var body: some View {
    List {
      if let n = book.data.notes.first(where: { $0.id == note.id && $0.valid(.now) }) {
        Section(n.location.title) {
          if let topic = n.topic { Text(topic).font(.headline) }
          Text(n.text).font(.title3.bold())
          Text(n.why)
          if n.origin == .community { Text("Unbestätigt") }
          if n.origin == .experience {
            Text("Bitte vor Ort erneut prüfen.")
            Button("Jetzt vor Ort bestätigen") {
              var updated = n
              updated.created = .now
              _ = book.remember([updated], replacing: n.id)
            }
          }
          Button("Anhören") { book.say(n.summary, force: true) }
          Button("Woher weißt du das?") { book.say(n.why, force: true) }
          NavigationLink("Angabe ändern") { MemoryEditor(draft: n, editing: true) }
        }
        if n.origin == .community {
          Section("Hinweis melden") {
            Text(
              "Du kannst selbst eine Meldung an die Quelle teilen. Prüfe den Empfänger. Die Meldung enthält den Ort und den Hinweis."
            )
            ShareLink(
              item: "Bitte prüft diesen Hinweis für " + n.location.title + " vom "
                + n.created.formatted() + ". " + n.text
            ) { Label("Meldung teilen", systemImage: "square.and.arrow.up") }
          }
        }
        Button(
          n.origin == .community ? "Hinweis lokal zurückziehen" : "Angabe vergessen",
          role: .destructive
        ) { deleting = true }
      } else {
        Text("Angabe nicht mehr gültig.")
      }
    }.navigationTitle("Erinnerung")
      .onDisappear {
        book.voice.stop()
        book.last = ""
      }
      .alert("Diese Angabe löschen?", isPresented: $deleting) {
        Button("Löschen", role: .destructive) { if book.forget([note.id]) { dismiss() } }
        Button("Abbrechen", role: .cancel) {}
      }
  }
}
struct ForgetPlace: View {
  @Environment(Book.self) var book
  @Environment(\.dismiss) var dismiss
  let place: Place
  @State private var confirm = false
  var body: some View {
    let notes = book.data.notes.filter { $0.placeID == place.id }
    List {
      Section("Wird entfernt · " + place.title) {
        ForEach(notes) { Text($0.summary) }
        if book.data.trip.placeID == place.id {
          Text(
            "Auch die aktuelle Reise wird beendet. Zugehörige Punkte und Reisehinweise werden gelöscht."
          ).font(.headline)
          if !book.data.trip.anchor.isEmpty {
            Text("Orientierungspunkt · " + book.data.trip.anchor)
          }
          Text(book.data.trip.brief)
          ForEach(book.data.alarms.filter(\.journey)) {
            Text("Reisehinweis · " + $0.text + " · " + $0.date.formatted())
          }
        }
      }
      Text(
        "Exportierte Dateien bleiben erhalten. Die Löschung kann nicht rückgängig gemacht werden.")
      Button("Abbrechen") { dismiss() }
      Button(
        book.data.trip.placeID == place.id ? "Ort vergessen und Reise beenden" : "Ort vergessen",
        role: .destructive
      ) { confirm = true }
    }.navigationTitle("Löschung prüfen")
      .alert(
        book.data.trip.placeID == place.id
          ? "Ort und Angaben löschen und Reise beenden?"
          : "Ort und alle gezeigten Angaben löschen?", isPresented: $confirm
      ) {
        Button("Löschen", role: .destructive) {
          if book.forget(Set(notes.map(\.id)), place: place.id) { dismiss() }
        }
        Button("Abbrechen", role: .cancel) {}
      }
  }
}
