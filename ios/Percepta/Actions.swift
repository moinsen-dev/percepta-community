import AVFoundation
import SwiftUI

extension Conversation {
  var plan: Journey { book.data.trip }
  var list: String {
    let names = book.data.items.filter { !$0.done }.map(\.name)
    return names.isEmpty ? "Nichts offen." : "Offen sind " + names.joined(separator: ", ") + "."
  }
  var selected: Note? { book.data.notes.first { $0.id == current && $0.valid(.now) } }
  func store(_ change: (inout Journal) -> Void) -> Bool {
    let original = book.data
    change(&book.data)
    if book.save() { return true }
    book.data = original
    return false
  }
  func shop(_ change: (inout Journal) -> Void) -> String {
    let original = book.data.items
    guard store(change) else { return "Liste nicht gespeichert." }
    book.undo = original
    return book.shortAnswers ? "Liste geändert." : list
  }
  func matches(_ name: String) -> [Place] {
    let query = Self.normal(name)
    if query.isEmpty {
      let id = book.activeShop ?? plan.placeID
      return book.data.places.filter { $0.id == id }
    }
    return book.data.places.filter {
      Self.normal($0.title) == query || Self.normal($0.name) == query
    }
  }
  func perform(_ op: OperationRequest, _ words: String) async -> String {
    let text = op.text.cleaned
    let place = op.ort.cleaned
    let value = op.wert.cleaned
    let places = matches(place)
    let context = places.first
    let whereExactly = "Welcher Ort? " + places.map(\.title).joined(separator: " oder ")
    let now = Date()
    let question = Self.normal(words)
    if ["nachfrage", "eingang", "punkt", "richtung", "linie", "wissen"].contains(op.action)
      && [
        "was weißt du", "was weisst du", "was habe ich", "was haben wir", "was war noch",
        "wie war das", "erinnerst du",
      ].contains(where: { question.contains($0) })
    {
      let named = book.data.places.filter {
        (" " + question + " ").contains(" " + Self.normal($0.title) + " ")
      }
      if named.count == 1, let match = named.first {
        return await perform(
          .init("wissen", op.action == "wissen" ? text : "", ort: match.title), "")
      }
    }
    switch op.action {
    case "nachfrage": return "Nicht ausgeführt. " + (text.nonempty ?? "Bitte genauer nachfragen.")
    case "ziel":
      guard !text.isEmpty else { return "Wohin möchtest du?" }
      let candidates = matches(text)
      guard candidates.count <= 1 else {
        return "Welcher Ort? " + candidates.map(\.title).joined(separator: " oder ")
      }
      let p = candidates.first
      let target = Journey(placeID: p?.id, detail: p?.detail, destination: p?.name ?? text)
      if Self.normal(target.title) != Self.normal(plan.title) {
        guard store({ $0.trip = target }) else { return "Ziel nicht gespeichert." }
        book.shoppingPlaceID = nil
        book.overrideShopping = false
        current = nil
      }
      let hints =
        book.data.currentNotes(at: now).isEmpty
        ? "" : " Persönliche Hinweise vorhanden. Auf Wunsch abfragen."
      return "Reiseziel " + plan.title + "." + hints
        + (book.data.alarms.contains(where: \.journey) ? " Bestehende Reisewecker prüfen." : "")
    case "eingang", "linie", "richtung", "punkt", "reiseplan", "pause", "fortsetzen", "reiseende",
      "navigation":
      guard !plan.destination.isEmpty else { return "Noch kein Reiseziel. Wohin möchtest du?" }
      switch op.action {
      case "reiseende": return ask(.endTrip, "Reise nach \(plan.title) und Reisewecker beenden?")
      case "navigation":
        guard
          let url = URL(string: "https://maps.apple.com/")?.appending(queryItems: [
            URLQueryItem(name: "daddr", value: plan.title)
          ])
        else { return "Karten nicht verfügbar." }
        return ask(
          .navigate(url), "Ziel \(plan.title) an Apple Karten übergeben? Dabei endet das Gespräch.")
      case "reiseplan": break
      case "pause", "fortsetzen":
        guard store({ $0.trip.paused = op.action == "pause" }) else {
          return "Änderung fehlgeschlagen."
        }
      default:
        guard !text.isEmpty else { return "Welche Angabe soll ich übernehmen?" }
        guard
          store({ j in
            switch op.action {
            case "eingang": j.trip.via = text
            case "linie": j.trip.line = text
            case "richtung": j.trip.direction = text
            default:
              j.trip.anchor = text
              j.trip.confirmed = now
            }
          })
        else { return "Änderung fehlgeschlagen." }
      }
      return (plan.paused ? "Pausiert. " : "Dein Plan. ") + plan.brief + ". " + lastAnchor
    case "standort":
      return ask(.location, "Adresse über Apple abrufen und für die Antwort mit OpenAI teilen?")
    case "liste": return list
    case "einkaufen":
      guard !text.isEmpty else { return "Was möchtest du einkaufen?" }
      return shop { $0.add(text) }
    case "abhaken", "ersetzen":
      let hits = book.data.items.indices.filter {
        !book.data.items[$0].done
          && (text.isEmpty || Self.normal(book.data.items[$0].name) == Self.normal(text))
      }
      guard let i = hits.first, hits.count == 1 || (text.isEmpty && op.action == "abhaken") else {
        return "Kein eindeutiger Artikel. " + list
      }
      if op.action == "ersetzen" {
        guard !value.isEmpty, !text.isEmpty else { return "Was soll wodurch ersetzt werden?" }
        return shop { $0.items[i].name = value }
      }
      return shop { $0.items[i].done = true }
    case "rueckgaengig":
      guard let undo = book.undo, store({ $0.items = undo }) else {
        return "Keine Rücknahme möglich."
      }
      book.undo = nil
      return "Zurückgenommen. " + list
    case "aufraeumen": return ask(.clean, "Erledigte Artikel entfernen?")
    case "laden":
      guard places.count == 1, let context else {
        return places.isEmpty ? "Filiale nicht gespeichert." : whereExactly
      }
      book.shoppingPlaceID = context.id
      book.overrideShopping = false
      current = nil
      return "Einkauf in \(context.title)."
    case "orte":
      return book.data.places.map(\.title).joined(separator: ", ").nonempty
        ?? "Keine gespeicherten Orte."
    case "wissen", "merken", "vorliebe", "ort_loeschen":
      guard places.count <= 1 else { return whereExactly }
      if op.action == "wissen" {
        current = nil
        let notes = book.data.notes.filter {
          $0.valid(now)
            && (context != nil ? $0.placeID == context?.id : place.isEmpty && !text.isEmpty)
        }
        let found =
          text.isEmpty
          ? notes
          : notes.filter {
            $0.text.localizedCaseInsensitiveContains(text)
              || $0.location.title.localizedCaseInsensitiveContains(text)
          }
        let matches = found.isEmpty && context != nil ? notes : found
        guard !matches.isEmpty else {
          return "Keine gültige Angabe für diese Anfrage. Gegebenenfalls nach dem Ort fragen."
        }
        if matches.count == 1 { current = matches.first?.id }
        if let context, matches.count > 1 {
          return book.data.briefing(
            at: context.id, now: now, plan: context.id == plan.placeID ? plan.via : "")
        }
        return matches.prefix(3).map(\.summary).joined(separator: " ")
      }
      if op.action == "ort_loeschen" {
        guard let context else { return "Ort nicht eindeutig gespeichert." }
        let count = book.data.notes.filter { $0.placeID == context.id }.count
        return ask(
          .erase(context),
          "Ort \(context.title) mit \(count) Angaben löschen?"
            + (plan.placeID == context.id ? " Auch Reise und Reisewecker entfallen." : ""))
      }
      let name = context?.name ?? (place.isEmpty ? plan.destination : place)
      guard !name.isEmpty else { return "Für welchen Ort soll ich das speichern?" }
      let preference = op.action == "vorliebe"
      let focus: Focus? =
        preference
        ? (value == "preis"
          ? .price : value == "kurz" ? .quiet : value == "ausführlich" ? .loud : nil) : nil
      guard (!preference && !text.isEmpty) || focus != nil else {
        return "Was genau soll ich mir merken?"
      }
      let today = value == "heute"
      let note = Note(
        place: name, text: focus?.rawValue ?? text,
        until: today ? Calendar.current.dateInterval(of: .day, for: now)?.end : nil,
        placeID: context?.id, detail: context?.detail ?? (place.isEmpty ? plan.detail : nil),
        kind: preference ? .preference : .experience, duration: today ? .today : .always,
        focus: focus)
      return ask(
        .memory(note, nil),
        "Für \(note.location.title) \(today ? "nur heute":"bis zum Widerruf") speichern? \(note.text)"
      )
    case "quelle": return selected?.why ?? "Bitte zuerst die konkrete Angabe suchen."
    case "korrigieren", "vergessen":
      guard let n = selected else {
        return "Welche einzelne Angabe? Bitte zuerst nach Ort und Stichwort fragen."
      }
      if op.action == "vergessen" {
        return ask(.delete(n), "Angabe \(n.text) für \(n.location.title) löschen?")
      }
      guard !text.isEmpty, n.origin == .experience else {
        return "Bitte den neuen Wortlaut der eigenen Notiz nennen."
      }
      var updated = n
      updated.text = text
      updated.created = now
      return ask(.memory(updated, n.id), "Für \(n.location.title) durch \(text) ersetzen?")
    case "termine":
      return book.data.alarms.map { $0.text + " " + $0.date.formatted() }.joined(separator: ". ")
        .nonempty ?? "Keine Zeitpläne."
    case "wecker": return prepareAlarm(text, value, place)
    case "wecker_loeschen", "verschieben":
      let hits = book.data.alarms.filter {
        text.isEmpty || $0.text.localizedCaseInsensitiveContains(text)
      }
      guard hits.count == 1, let alarm = hits.first else {
        return "Kein eindeutiger Termin. Bitte den Namen nennen."
      }
      if op.action == "wecker_loeschen" {
        return ask(.cancel(alarm), "Erinnerung \(alarm.text) löschen?")
      }
      await book.schedule(alarm, later: true)
      return "Zusätzlicher Hinweis in zehn Minuten."
    case "kamera_an":
      if call.video { return "Kamera ist schon an. Nur neue Bilder auswerten." }
      return ask(
        .camera,
        "Die Rückkamera zeigt OpenAI deine Umgebung. Keine privaten Briefe zeigen. Kamera jetzt einschalten?"
      )
    case "kamera_aus":
      call.cameraOff()
      return "Kamera aus. Die früheren Bilder sind veraltet."
    case "lesen":
      if call.video { return "Die Kamera ist aktiv. Bitte nur das aktuell sichtbare Bild lesen." }
      let command = Self.normal(text)
      if command == "lesebeispiel" || command == "seiten löschen"
        || (pages.isEmpty == false
          && !["foto lesen", "foto wiederholen", "nächste seite", "brief lesen", "text lesen"]
            .contains(command))
      {
        if await readCommand(text, command) { return reply }
      }
      return ask(
        .read(command == "nächste seite" ? command : "foto lesen"),
        "Ein Foto lokal lesen und erkannten Text an OpenAI übermitteln? Für private Post lieber die lokale Leseansicht öffnen."
      )
    case "einstellung": return settings(Self.normal(text))
    case "konto":
      return
        "Vor diesem Gespräch waren \(call.seconds) Sekunden verfügbar. Noch höchstens \(call.remaining) Sekunden im Gespräch. Erst danach wird abgerechnet."
    case "oeffnen":
      let destinations: [String: Home.Page] = [
        "unterwegs": .trip, "alltag": .daily, "einkauf": .list, "notizen": .notes,
        "vorlesen": .read, "erinnerungen": .alerts, "einstellungen": .audio,
        "gerätewechsel": .transfer,
      ]
      guard let page = destinations[Self.normal(text)] else {
        return "Welche Ansicht möchtest du öffnen?"
      }
      requestedPage = page
      return "Ansicht \(text) ausgewählt. Sie ist beim Schließen des Gesprächs sichtbar."
    default: return "Keine Änderung. Bitte genauer nachfragen."
    }
  }
  func confirm(_ action: PendingAction) async -> String {
    switch action {
    case .memory(let n, let old):
      guard book.remember([n], replacing: old) else { return "Speichern fehlgeschlagen." }
      current = n.id
      return "Gespeichert. " + n.summary
    case .delete(let n):
      guard book.data.notes.contains(n), book.forget([n.id]) else { return "Nicht gelöscht." }
      current = nil
      return "Angabe gelöscht."
    case .erase(let place):
      guard book.forget([], place: place.id) else { return "Nicht gelöscht." }
      current = nil
      return "Ort gelöscht."
    case .clean: return shop { $0.items.removeAll(where: \.done) }
    case .cancel(let a):
      book.cancel(a)
      return book.error ?? "Termin gelöscht."
    case .alarm(let a):
      await book.schedule(a)
      if let error = book.error {
        book.error = nil
        return error
      }
      return "Erinnerung gespeichert."
    case .navigate(let url):
      if !simulate {
        stop(silent: true)
        await UIApplication.shared.open(url)
      }
      return "Übergabe an Karten."
    case .endTrip:
      book.endTrip()
      return book.error ?? "Reise beendet."
    case .location:
      let token = session
      var response: String?
      locator.callback = { response = $0 }
      locator.start()
      for _ in 0..<90 where response == nil && token == session && !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(100))
      }
      locator.busy = false
      locator.callback = nil
      return (response ?? "Standort unbekannt.") + " " + lastAnchor
    case .camera:
      clearPicture()
      return await call.cameraOn()
        ? "Kamera an. Nur neue Bilder beschreiben." : "Kamera nicht verfügbar. Kein Bild."
    case .read(let command):
      guard await readCommand(command, command) else { return "Bitte Aufnahme wiederholen." }
      return reply
    }
  }
  func prepareAlarm(_ label: String, _ time: String, _ recurrence: String) -> String {
    let cal = Calendar.current
    var date: Date?
    if time.hasPrefix("+"), let minutes = Int(time.dropFirst()), (1...10080).contains(minutes) {
      date = Date().addingTimeInterval(Double(minutes) * 60)
    } else {
      let parts = time.split(separator: ":").compactMap { Int($0) }
      if parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) {
        let start =
          recurrence == "morgen"
          ? cal.dateInterval(of: .day, for: Date())!.end.addingTimeInterval(-1) : Date()
        date = cal.nextDate(
          after: start, matching: DateComponents(hour: parts[0], minute: parts[1]),
          matchingPolicy: .nextTime)
      }
    }
    guard let date, !label.isEmpty else { return "Bitte Uhrzeit und Inhalt nennen." }
    let a = Alarm(
      text: label, date: date, daily: recurrence == "täglich",
      journey: recurrence == "reise" && !plan.destination.isEmpty)
    return ask(
      .alarm(a),
      "Erinnerung \(label) \(a.daily ? "täglich ab":"am") \(date.formatted()) einrichten? Nur nach Uhrzeit."
    )
  }
  func settings(_ name: String) -> String {
    switch name {
    case "kurz", "ausführlich": book.data.quiet = name == "kurz"
    case "langsamer", "schneller":
      book.data.rate = min(0.6, max(0.32, book.data.rate + (name == "schneller" ? 0.045 : -0.045)))
    case "lautsprecher an", "lautsprecher aus": book.data.speaker = name.hasSuffix("an")
    case "vibration an", "vibration aus":
      UserDefaults.standard.set(name.hasSuffix("aus"), forKey: "noHaptics")
    case "große schrift", "normale schrift": book.data.large = name == "große schrift"
    case "startansage an", "startansage aus":
      UserDefaults.standard.set(name.hasSuffix("aus"), forKey: "introOff")
    case "stimme juni", "stimme nuri", "stimme flitz":
      UserDefaults.standard.set(String(name.dropFirst(7)), forKey: "liveVoice")
      return "Stimme für das nächste Gespräch eingestellt."
    default: return "Diese Einstellung kenne ich nicht."
    }
    return book.save()
      ? "Einstellung übernommen. Tempo und Lautsprecherauswahl betreffen die lokale Ausgabe."
      : "Nicht gespeichert."
  }
  var lastAnchor: String {
    guard let date = plan.confirmed else { return "Kein bestätigter Orientierungspunkt." }
    return
      "Zuletzt von dir bestätigt um \(date.formatted()): \(plan.anchor). Aktuelle Richtung unbekannt."
  }
}
extension String { fileprivate var nonempty: String? { isEmpty ? nil : self } }
