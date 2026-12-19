import AVFoundation
import CoreLocation
import MapKit
import SwiftUI
import UserNotifications

extension Conversation {
  var plan: Journey { book.data.trip }
  var list: String {
    let rows = book.data.items.filter { !$0.done }.map(\.name)
    return rows.isEmpty ? "Nichts mehr offen." : "Offen sind " + rows.joined(separator: ", ") + "."
  }
  var place: UUID? { book.activeShop ?? plan.placeID }
  func result(_ text: String) {
    if let error = book.error {
      book.error = nil
      say(error)
      return
    }
    say(text)
  }
  func saved(_ message: String) {
    if book.save() { say(message) } else { result("Nicht gespeichert.") }
  }
  func trip(_ name: String, _ p: Place? = nil) {
    guard !name.cleaned.isEmpty else {
      step = .destination
      say("Wohin möchtest du?", clip: "goal")
      return
    }
    let candidates = book.data.places.filter {
      Self.normal($0.name) == Self.normal(name)
        || Self.normal($0.title.replacingOccurrences(of: ",", with: "")) == Self.normal(name)
        || Self.normal($0.name + " " + $0.detail) == Self.normal(name)
    }
    if p == nil && candidates.count > 1 {
      step = .choose(candidates)
      say("Welcher Ort? " + candidates.map(\.title).joined(separator: " oder "))
      return
    }
    let found = p ?? candidates.first
    let old = plan
    let next = Journey(placeID: found?.id, detail: found?.detail, destination: found?.name ?? name)
    if old.title == next.title {
      say("Ziel bleibt \(old.title). Sage Reiseplan oder Navigation.")
      return
    }
    book.data.trip = next
    if !book.save() {
      book.data.trip = old
      result("Ziel nicht gespeichert.")
      return
    }
    book.shoppingPlaceID = nil
    book.overrideShopping = false
    let info =
      book.data.currentNotes(at: .now).isEmpty
      ? "" : " Persönliche Hinweise vorhanden. Sag Ortswissen."
    let reminders =
      book.data.alarms.contains(where: \.journey)
      ? " Die bisherigen Reisezeiten gelten weiter. Bitte prüfen." : ""
    say(
      "Ziel \(next.title).\(info)\(reminders) Sag Navigation für Apple Karten, oder Eingang und den Namen. Keine Hinderniswarnung.",
      from: "Dein gerade gespeichertes Reiseziel.")
  }
  func add(_ raw: String) {
    let lines = raw.replacingOccurrences(of: " und ", with: ",", options: .caseInsensitive)
      .replacingOccurrences(of: " Komma ", with: ",", options: .caseInsensitive)
    let old = book.data.items
    book.changeList("Hinzugefügt") { $0.add(lines) }
    if book.error != nil { book.data.items = old }
    result(book.shortAnswers ? "Erfasst." : list + " Sag hab ich, um den ersten Artikel abzuhaken.")
  }
  func saveNote(_ n: Note, replacing: UUID? = nil) {
    guard book.remember([n], replacing: replacing) else {
      result("Nicht gespeichert.")
      return
    }
    current = n.id
    say("Gespeichert. " + n.summary, from: n.why)
  }
  func remember(_ text: String, preference: Focus? = nil) {
    guard !plan.destination.isEmpty else {
      say("Zuerst ein Ziel nennen. Zum Beispiel Ziel Gemeindehaus Nord.")
      return
    }
    let n = Note(
      place: plan.destination, text: text, placeID: plan.placeID, detail: plan.detail,
      kind: preference == nil ? .experience : .preference, focus: preference)
    step = .duration(n)
    say(
      "Für \(n.location.title): \(text). Sage nur heute, immer an diesem Ort, bis zum Umbau oder vergiss das."
    )
  }
  func alarm(_ raw: String) {
    let calendar = Calendar.current
    let s = raw.replacingOccurrences(of: " Uhr ", with: ":", options: .caseInsensitive)
    let pattern = #"\b([01]?\d|2[0-3])(?:[:.]([0-5]\d))?\b"#
    guard let range = s.range(of: pattern, options: .regularExpression) else {
      say("Nenne die Uhrzeit zuerst. Zum Beispiel erinnere mich um 8 Uhr an den Termin.")
      return
    }
    let parts = s[range].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    let daily = Self.normal(raw).contains("täglich")
    let matches = DateComponents(hour: parts[0], minute: parts.count > 1 ? parts[1] : 0)
    guard let date = calendar.nextDate(after: .now, matching: matches, matchingPolicy: .nextTime)
    else {
      say("Uhrzeit nicht erkannt.")
      return
    }
    let label = String(s[range.upperBound...]).trimmingCharacters(
      in: CharacterSet(charactersIn: " :.")
    ).replacingOccurrences(
      of: #"^(Uhr |an |täglich )+"#, with: "", options: [.regularExpression, .caseInsensitive])
    let travel = raw.lowercased().contains("ausstieg") || raw.lowercased().contains("abfahrt")
    let a = Alarm(
      text: label.isEmpty ? (travel ? "Reisehinweis" : "Erinnerung") : label, date: date,
      daily: daily, journey: travel && !daily && !plan.destination.isEmpty)
    step = .alarm(a)
    say(
      "\(a.text), \(daily ? "täglich ab":"einmal am") \(date.formatted(date:.abbreviated,time:.shortened)). Nur nach Uhrzeit. Mit ja bestätigen."
    )
  }
  func execute(_ input: String) async {
    let raw = input.replacingOccurrences(
      of: #"(?i)^(?:hey )?per[cz]epta[,.]?\s+"#, with: "", options: .regularExpression
    ).trimmingCharacters(
      in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
    let w = Self.normal(raw)
    let token = session
    func rest(_ prefix: String) -> String? {
      guard raw.lowercased().hasPrefix(prefix + " ") else { return nil }
      return String(raw.dropFirst(prefix.count + 1)).cleaned
    }
    func isOne(_ values: String...) -> Bool { values.contains(w) }
    if isOne("stopp", "stop", "ruhe", "beenden", "mikrofon aus") {
      stop(pause: w != "ruhe")
      return
    }
    if w == "vergiss das", case .idle = step,
      let n = book.data.notes.first(where: { $0.id == current })
    {
      step = .erase(n.id)
      say("\(n.text) löschen? Ja oder nein.")
      return
    }
    if isOne("abbrechen", "nein", "vergiss das") {
      step = .idle
      say("Verworfen. Was möchtest du tun?")
      return
    }
    if isOne("noch einmal", "nochmal", "noch mal", "wiederholen", "was ist passiert") {
      say(reply, from: source, clip: prompt)
      return
    }
    if isOne("woher weißt du das", "quelle", "woher weisst du das") {
      say(source, from: source)
      return
    }
    let yes = isOne("ja", "bestätigen", "ja bitte", "speichern")
    let pending = step
    step = .idle
    switch pending {
    case .live(let video, let seconds):
      if isOne("live starten", "live starten bitte", "life starten", "live start") {
        startLive(video, seconds)
      } else {
        say("Live nicht gestartet. Mikrofon bleibt nur für lokale Befehle aktiv.")
      }
      return
    case .endTrip where yes:
      book.endTrip()
      if let n = book.suggestion {
        book.suggestion = nil
        step = .duration(n)
        say("Reise beendet. \(n.text) merken? Nur heute, immer an diesem Ort oder vergiss das.")
      } else {
        result("Reise beendet.")
      }
      return
    case .navigate(let url) where yes:
      stop(silent: true, pause: false)
      if !simulate { await UIApplication.shared.open(url) }
      return
    case .alarm(let alarm) where yes:
      if !simulate {
        await book.schedule(alarm)
        if token == session { result("Erinnerung gespeichert.") }
      }
      return
    case .cancelAlarm(let a) where yes:
      book.cancel(a)
      result("Erinnerung gelöscht.")
      return
    case .person(let phrase) where yes:
      say(phrase, from: "Deine vorbereitete Frage.")
      return
    case .forget(let p) where yes:
      if book.forget([], place: p.id) {
        current = nil
        say("Ort vergessen.")
      } else {
        result("Nicht gelöscht.")
      }
      return
    case .erase(let id) where yes:
      if book.forget([id]) {
        current = nil
        say("Angabe vergessen.")
      } else {
        result("Nicht gelöscht.")
      }
      return
    case .bookmark(let note) where yes:
      saveNote(note)
      return
    case .review(var n):
      guard
        let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
          .firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw))?.date, d > Date()
      else {
        step = pending
        say("Bitte ein zukünftiges Datum oder abbrechen.")
        return
      }
      n.duration = .review
      n.until = d
      step = .bookmark(n)
      say(n.text + " bis " + d.formatted() + ". Speichern?")
      return
    case .duration(var n):
      if isOne("nur heute", "heute") {
        n.duration = .today
        n.until = Calendar.current.dateInterval(of: .day, for: .now)?.end
      } else if isOne("immer", "immer an diesem ort", "dauerhaft") {
        n.duration = .always
      } else if isOne("bis zum umbau", "bis zum datum") {
        step = .review(n)
        say("Wann soll die Angabe verfallen? Nenne das Prüfdatum.")
        return
      } else {
        step = pending
        say("Nur heute, immer, bis zum Umbau oder vergiss das?")
        return
      }
      saveNote(n)
      return
    case .edit(var n):
      n.text = raw
      n.created = .now
      saveNote(n, replacing: n.id)
      return
    case .destination:
      trip(raw)
      return
    case .choose(let choices):
      let hits = choices.filter {
        Self.normal($0.detail) == w
          || Self.normal($0.title).replacingOccurrences(of: ",", with: "") == w
      }
      guard hits.count == 1, let p = hits.first else {
        step = pending
        say("Ortszusatz nicht eindeutig. Bitte wiederholen oder abbrechen.")
        return
      }
      trip(p.name, p)
      return
    case .items where !isOne("liste", "liste vorlesen", "was fehlt", "hilfe"):
      add(raw)
      return
    case .note:
      remember(raw)
      return
    default: break
    }
    if isOne("hilfe", "menü", "start", "was kannst du", "zurück zum start") {
      say(
        "Sag Hilfe und das Thema. Unterwegs, Einkauf, Lesen, Notizen oder Live. Oder sag Einstellungen, Erinnerungen, Guthaben oder Stopp."
      )
      return
    }
    if w == "hilfe unterwegs" {
      say(
        "Sag Ziel und Ort. Dann Eingang, Linie, Richtung oder Punkt mit deiner Angabe. Frag wo bin ich, Reiseplan oder sag Navigation. Sag Abfahrt oder Ausstieg mit Uhrzeit."
      )
      return
    }
    if w == "hilfe lesen" {
      say(
        "Sag Foto lesen, nächste Seite, ganze Seite, Zeile und Nummer, finde und ein Wort, Summe, Preis, Datum oder Seiten löschen. Für einen Versuch ohne Kamera sag Lesebeispiel."
      )
      return
    }
    if w == "hilfe einkauf" {
      say(
        "Sag Einkaufsliste und die Artikel, hab ich, rückgängig oder was fehlt. Zum Lesen sag Produkt lesen. Preis und Datum kannst du nachfragen."
      )
      return
    }
    if w == "hilfe notizen" {
      say(
        "Wähle zuerst ein Ziel. Dann sag merk dir und deinen Satz. Mit Ortswissen, Angabe und Nummer, Quelle, korrigieren oder vergiss das bearbeitest du dein Wissen."
      )
      return
    }
    if w == "hilfe live" {
      say(
        "Livegespräch ist nur Ton. Livehilfe sendet auch Bilder. Sag die Sekunden dazu, etwa Livehilfe 30 Sekunden. Im Gespräch führt Percepta lokal zurück. Live beenden schaltet ab."
      )
      return
    }
    if isOne("hörprobe", "stimme ausprobieren", "live stimme ausprobieren") {
      say("Aufnahme einer echten Live-Antwort.", from: "Aufnahme, ohne Netz.", clip: "testA")
      return
    }
    if isOne("stimme juni", "stimme nuri", "stimme flitz") {
      UserDefaults.standard.set(String(w.dropFirst(7)), forKey: "liveVoice")
      say("Für das nächste Livegespräch eingestellt.")
      return
    }
    if w.hasPrefix("livegespräch ") || w.hasPrefix("livehilfe ") || w.hasPrefix("live mit kamera ")
    {
      let parts = w.split(separator: " ")
      guard let seconds = parts.compactMap({ Int($0) }).first, [15, 30, 60, 120].contains(seconds),
        !w.contains("minute")
      else {
        say("Wähle 15, 30, 60 oder 120 Sekunden.")
        return
      }
      await offer(video: !w.hasPrefix("livegespräch"), duration: seconds)
      return
    }
    if isOne(
      "live", "live gespräch", "livegespräch", "life gespräch", "live telefonieren", "gpt live",
      "live chat", "livechat", "live modus", "livemodus", "live starten", "live stimme",
      "live audio")
    {
      await offer(video: false)
      return
    }
    if isOne(
      "livehilfe", "live hilfe", "live video", "livevideo", "live mit kamera", "kamera live",
      "schau mit")
    {
      await offer(video: true)
      return
    }
    if isOne("guthaben", "verbrauch", "zeitkonto") {
      guard let access = call.server else {
        say("Kein Livezugang. Lokal bleibt alles verfügbar.")
        return
      }
      await call.check(access)
      if token == session { say(call.status, from: "Zeitkonto auf deinem Server.") }
      return
    }
    if isOne("status", "vor der abfahrt", "technik") {
      UIDevice.current.isBatteryMonitoringEnabled = true
      let level = Int(UIDevice.current.batteryLevel * 100)
      let output =
        AVAudioSession.sharedInstance().currentRoute.outputs.first?.portName ?? "unbekannt"
      say(
        "Lokal, Kamera aus. Mikrofon für Befehle. Ausgabe \(output). \(level<0 ? "":"Akku \(level) Prozent.") \(plan.brief). Keine Hinderniserkennung oder Liveabfahrten."
      )
      return
    }
    if isOne(
      "leiser", "nur das nötigste", "kurz", "ausführlich", "langsamer", "schneller", "lautsprecher",
      "ausgabe über lautsprecher", "lautsprecher aus", "vibration aus", "vibration an")
    {
      if w.contains("lautsprecher") {
        book.data.speaker = !w.hasSuffix("aus")
      } else if w.contains("vibration") {
        UserDefaults.standard.set(w.hasSuffix("aus"), forKey: "noHaptics")
      } else if w == "langsamer" || w == "schneller" {
        book.data.rate = min(0.6, max(0.32, book.data.rate + (w == "schneller" ? 0.045 : -0.045)))
      } else {
        book.data.quiet = w != "ausführlich"
      }
      saved("Einstellung übernommen.")
      return
    }
    if isOne("unterwegs", "ziel", "reise", "ich möchte los") {
      step = .destination
      say("Wohin möchtest du?", clip: "goal")
      return
    }
    if let goal = rest("ziel") ?? rest("ich möchte nach") ?? rest("bring mich zu") ?? rest(
      "ich möchte zum") ?? rest("zum") ?? rest("zur") ?? rest("navigiere zu")
    {
      trip(goal)
      return
    }
    if isOne("wo bin ich", "standort", "adresse") {
      busy = true
      locator.callback = { [weak self] value in
        guard let self, token == self.session else { return }
        self.busy = false
        self.say(
          value + " " + self.lastAnchor, from: "Apple Standortabfrage und eigene Bestätigung.")
      }
      locator.start()
      return
    }
    if w == "weiter" && !pages.isEmpty {
      _ = await readCommand(raw, w)
      return
    }
    if isOne(
      "pause", "reise pausieren", "weiter", "fortsetzen", "reise fortsetzen", "reiseplan",
      "wo war ich gerade", "wo war ich", "navigation", "reise beenden",
      "ab hier kenne ich mich aus", "rückweg")
    {
      guard !plan.destination.isEmpty else {
        say("Kein Ziel gespeichert. Sag Ziel und den Ort.")
        return
      }
      switch w {
      case "reise beenden", "ab hier kenne ich mich aus":
        step = .endTrip
        say("Reise mit Reisehinweisen beenden? Ja oder nein.")
      case "navigation":
        if let url = URL(string: "https://maps.apple.com/")?.appending(queryItems: [
          URLQueryItem(name: "daddr", value: plan.title)
        ]) {
          step = .navigate(url)
          say("Ziel \(plan.title) an Apple Karten übergeben? Ja oder nein.")
        }
      case "pause", "reise pausieren":
        book.data.trip.paused = true
        saved("Reise pausiert. Zeitliche Erinnerungen bleiben aktiv.")
      case "weiter", "fortsetzen", "reise fortsetzen":
        book.data.trip.paused = false
        saved("Reise fortgesetzt. \(plan.brief). Standort und Richtung neu prüfen. " + lastAnchor)
      case "rückweg":
        step = .destination
        say("Bitte nenne das Rückziel. Richtung und Zugänge müssen erneut geprüft werden.")
      default:
        say(
          plan.brief + ". " + lastAnchor, from: "Dein Reiseplan und der von dir bestätigte Punkt.")
      }
      return
    }
    for (label, key) in [
      ("eingang", \Journey.via), ("linie", \Journey.line), ("richtung", \Journey.direction),
      ("orientierungspunkt", \Journey.anchor), ("punkt", \Journey.anchor),
      ("etage", \Journey.anchor),
    ] {
      if let value = rest(label) {
        guard !plan.destination.isEmpty else {
          say("Zuerst ein Reiseziel wählen.")
          return
        }
        book.data.trip[keyPath: key] = value
        if key == \Journey.anchor { book.data.trip.confirmed = .now }
        saved("Für diese Reise gespeichert. \(label) \(value).")
        return
      }
    }
    if isOne("orte", "meine orte") {
      say(
        book.data.places.isEmpty
          ? "Keine Orte gespeichert." : book.data.places.map(\.title).joined(separator: ", "))
      return
    }
    if isOne("einstellungen", "ausgabe") {
      say(
        "Sag langsamer, schneller, kurz, ausführlich, Lautsprecher aus, Vibration aus, Startansage aus oder Stimme Juni, Nuri oder Flitz für Live."
      )
      return
    }
    if isOne(
      "startansage aus", "startansage an", "automatisch vorlesen", "automatisch vorlesen aus",
      "große schrift", "normale schrift")
    {
      if w.hasPrefix("startansage") {
        UserDefaults.standard.set(w.hasSuffix("aus"), forKey: "introOff")
      } else if w.contains("schrift") {
        book.data.large = w.hasPrefix("große")
      } else {
        book.data.automatic = !w.hasSuffix("aus")
      }
      saved("Einstellung übernommen.")
      return
    }
    if isOne("einkaufsliste", "einkaufen", "einkauf", "liste schreiben") {
      step = .items
      say("Was brauchst du? Nenne die Artikel in einem Satz.", clip: "items")
      return
    }
    if let items = rest("einkaufsliste") ?? rest("auf die liste") ?? rest("ich brauche")
      ?? rest("füge hinzu")
    {
      add(items)
      return
    }
    if isOne(
      "liste", "liste vorlesen", "was fehlt", "was fehlt noch", "offene artikel",
      "einkaufsliste vorlesen")
    {
      say(list, from: "Deine lokale Einkaufsliste.")
      return
    }
    if isOne("zurück", "rückgängig", "zurücknehmen", "undo") {
      guard let items = book.undo else {
        say("Keine Listenänderung zum Zurücknehmen.")
        return
      }
      book.data.items = items
      book.undo = nil
      saved("Zurückgenommen. " + list)
      return
    }
    if let replace = rest("ersetze"),
      let split = replace.range(of: " durch ", options: .caseInsensitive)
    {
      let old = String(replace[..<split.lowerBound])
      let new = String(replace[split.upperBound...])
      guard
        let idx = book.data.items.firstIndex(where: { Self.normal($0.name) == Self.normal(old) })
      else {
        say("Artikel nicht gefunden.")
        return
      }
      book.changeList("Ersetzt") { $0.items[idx].name = new }
      result(list)
      return
    }
    if isOne("hab ich", "habe ich", "streich das") || w.hasPrefix("streiche ")
      || w.hasPrefix("erledigt ")
    {
      let name = rest("streiche") ?? rest("erledigt")
      guard
        let idx = book.data.items.firstIndex(where: {
          !$0.done && (name == nil || Self.normal($0.name) == Self.normal(name!))
        })
      else {
        say("Kein passender offener Artikel.")
        return
      }
      let item = book.data.items[idx]
      book.changeList("Erledigt") { $0.items[idx].done = true }
      result(
        book.shortAnswers
          ? (book.data.items.first(where: { !$0.done })?.name ?? "Fertig.")
          : item.name + " erledigt. " + list)
      return
    }
    if isOne(
      "orts­wissen", "ortswissen", "was weißt du über diesen ort", "meine erinnerungen", "notizen",
      "was weißt du hier", "was weißt du über diesen ort hier")
    {
      guard let id = place else {
        say(
          book.data.places.isEmpty
            ? "Keine Orte gespeichert."
            : "Wähle ein Ziel. " + book.data.places.map(\.title).joined(separator: ", "))
        return
      }
      let notes = book.data.notes.filter { $0.placeID == id && $0.valid(.now) }
      current = notes.first?.id
      say(
        book.data.briefing(at: id, now: .now, plan: plan.via),
        from: notes.map(\.why).joined(separator: " "))
      return
    }
    if isOne("merk dir", "merken", "notiz") {
      step = .note
      say("Was soll ich für dieses Ziel behalten?")
      return
    }
    if w != "notiz löschen", let n = rest("merk dir") ?? rest("merke dir") ?? rest("notiz") {
      remember(n)
      return
    }
    if isOne("nur sorte und preis", "beim einkauf kurz antworten") {
      remember(raw, preference: w.contains("preis") ? .price : .quiet)
      return
    }
    if isOne("vergiss diesen ort", "ort vergessen"),
      let p = book.data.places.first(where: { $0.id == place })
    {
      step = .forget(p)
      let affected = book.data.notes.filter { $0.placeID == p.id }.map(\.text).joined(
        separator: ", ")
      say(
        "\(p.title). \(affected). \(p.id==plan.placeID ? "Auch die laufende Reise und ihre Reisehinweise werden entfernt.":"") Wirklich löschen? Ja oder nein."
      )
      return
    }
    if w.hasPrefix("angabe "), let i = Int(w.dropFirst(7)), let id = place {
      let notes = book.data.notes.filter { $0.placeID == id && $0.valid(.now) }
      guard notes.indices.contains(i - 1) else {
        say("Diese Nummer gibt es hier nicht.")
        return
      }
      let note = notes[i - 1]
      current = note.id
      say(note.summary, from: note.why)
      return
    }
    if isOne("korrigieren", "vergiss das bitte", "notiz löschen"),
      let n = book.data.notes.first(where: { $0.id == current })
    {
      if w == "korrigieren" {
        step = .edit(n)
        say("\(n.text). Wie lautet die Korrektur?")
      } else {
        step = .erase(n.id)
        say("\(n.text) löschen? Ja oder nein.")
      }
      return
    }
    if isOne("erinnerungen", "zeitpläne") {
      say(
        book.data.alarms.isEmpty
          ? "Keine Erinnerungen."
          : book.data.alarms.map { $0.text + " " + $0.date.formatted() }.joined(separator: ". "))
      return
    }
    if isOne("verschieben", "zehn minuten später", "erinnerung löschen"),
      let a = book.data.alarms.sorted(by: { $0.date < $1.date }).first
    {
      if w.contains("löschen") {
        step = .cancelAlarm(a)
        say("\(a.text) löschen? Ja oder nein.")
      } else if !simulate {
        await book.schedule(a, later: true)
        result("In zehn Minuten.")
      }
      return
    }
    if w.hasPrefix("erinnere") || w.hasPrefix("erinnerung ") || w.hasPrefix("ausstieg ")
      || w.hasPrefix("abfahrt ")
    {
      alarm(raw)
      return
    }
    if let phrase = rest("frage") ?? rest("frag") {
      step = .person(phrase)
      say("Soll ich die Frage laut vorlesen? Ja oder nein.")
      return
    }
    if isOne("alltag") {
      say("Sage Einkaufsliste, Vorlesen, Erinnerung oder Frage und deinen Satz.")
      return
    }
    if await readCommand(raw, w) { return }
    say(
      "Das habe ich nicht verstanden. Sag bitte Hilfe oder versuche es noch einmal.", clip: "retry")
  }
  var lastAnchor: String {
    guard let date = plan.confirmed else { return "Kein bestätigter Orientierungspunkt." }
    return
      "Zuletzt von dir bestätigt um \(date.formatted()): \(plan.anchor). Aktuelle Richtung unbekannt."
  }
}
