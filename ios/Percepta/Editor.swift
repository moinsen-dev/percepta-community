import SwiftUI

struct MemoryEditor: View {
  @Environment(Book.self) var book
  @Environment(\.dismiss) var dismiss
  @State var draft: Note
  var editing: Bool = false
  @State private var date = Date.now.addingTimeInterval(86400)
  @State private var detail = ""
  @State private var sender = ""
  @State private var topic = ""
  @State private var kind = Origin.experience
  @State private var duration = DurationChoice.today
  @State private var focus = Focus.normal
  var body: some View {
    Form {
      Section("Wo gilt die Angabe?") {
        LabeledContent("Ort · erforderlich") { Entry("Ort", $draft.place) }
        LabeledContent("Ortszusatz") { Entry("Etwa Nord", $detail) }
        Text("Nutze für gleichnamige Orte verschiedene Zusätze.").font(.callout)
      }
      Section("Quelle und Inhalt") {
        Picker("Quelle", selection: $kind) {
          ForEach(Origin.allCases, id: \.self) { Text($0.rawValue) }
        }
        if kind.external {
          Text("Absender erforderlich")
          Entry("Absender", $sender)
          Text(
            kind == .community
              ? "Unbestätigt. Nur lokal als öffentlicher Hinweis sichtbar."
              : "Öffentliche Information, nur hier gespeichert.")
        } else {
          Text("Privat · nur auf diesem iPhone")
        }
        if kind == .preference {
          Picker("Beim Einkauf", selection: $focus) {
            ForEach(Focus.allCases, id: \.self) { Text($0.rawValue) }
          }
          .onChange(of: focus) { _, value in if value != .normal { draft.text = value.rawValue } }
        }
        LabeledContent("Bezug") { Entry("Optional", $topic) }
        Text("Notiz · erforderlich")
        Entry("Notiz", $draft.text)
      }
      Section("Wie lange?") {
        Picker("Gültigkeit", selection: $duration) {
          ForEach(DurationChoice.allCases.filter { !kind.external || $0 != .always }, id: \.self) {
            Text($0.rawValue)
          }
        }.pickerStyle(.inline).labelsHidden()
        if duration == .review {
          Text("Einen Umbau erkennt die App nicht. Lege fest, wann du selbst nachprüfst.")
        }
        if duration == .today { Text("Die Notiz endet heute um Mitternacht.") }
        if duration == .fixed || duration == .review {
          DatePicker(
            duration == .review ? "Erneut prüfen am" : "Gültig bis", selection: $date,
            in: Date.now...)
          Text("Am Termin wird die Angabe ungültig und beim nächsten Öffnen entfernt.")
        }
      }
      Section {
        Button("Speichern") {
          draft.place = draft.place.cleaned
          if let original = book.data.places.first(where: { $0.id == draft.placeID }),
            original.name != draft.place || original.detail != detail.cleaned
          {
            draft.placeID = nil
          }
          draft.text = draft.text.cleaned
          draft.detail = detail.cleaned
          draft.kind = kind
          draft.sender = kind.external ? sender.cleaned : nil
          draft.focus = kind == .preference ? focus : nil
          draft.topic = topic.cleaned.isEmpty ? nil : topic.cleaned
          draft.created = .now
          draft.duration = duration
          switch duration {
          case .today: draft.until = Calendar.current.dateInterval(of: .day, for: .now)?.end
          case .always: draft.until = nil
          default: draft.until = date
          }
          if book.remember([draft], replacing: editing ? draft.id : nil) { dismiss() }
        }.disabled(
          draft.place.cleaned.isEmpty || draft.text.cleaned.isEmpty
            || (kind.external && (sender.cleaned.isEmpty || duration == .always)))
        Button("Vergiss das · Entwurf verwerfen", role: .cancel) { dismiss() }
      }
    }.navigationTitle(editing ? "Angabe ändern" : "Neue Erinnerung")
      .onAppear {
        detail = draft.detail ?? ""
        sender = draft.sender ?? ""
        topic = draft.topic ?? ""
        kind = draft.origin
        focus = draft.focus ?? .normal
        duration = draft.duration ?? (editing ? (draft.until == nil ? .always : .fixed) : .today)
        date = draft.until ?? date
      }
      .onChange(of: kind) { _, value in
        if value.external && duration == .always { duration = .today }
      }
  }
}
