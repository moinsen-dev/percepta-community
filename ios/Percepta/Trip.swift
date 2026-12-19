import CoreLocation
import MapKit
import SwiftUI

@MainActor @Observable final class Locator: NSObject, @preconcurrency CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  var result = ""
  var busy = false
  var callback: ((String) -> Void)?
  override init() {
    super.init()
    manager.delegate = self
  }
  func start() {
    busy = true
    result = "Standort wird geprüft"
    switch manager.authorizationStatus {
    case .notDetermined: manager.requestWhenInUseAuthorization()
    case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
    default: finish("Kein Standortzugriff. Du kannst einen eigenen Orientierungspunkt nennen.")
    }
  }
  func finish(_ message: String) {
    guard busy else { return }
    result = message
    busy = false
    callback?(message)
    callback = nil
  }
  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if busy && manager.authorizationStatus != .notDetermined { start() }
  }
  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    finish("Standort unklar.")
  }
  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let point = locations.last, point.horizontalAccuracy >= 0, point.horizontalAccuracy < 100,
      abs(point.timestamp.timeIntervalSinceNow) < 20
    else {
      finish("Position zu ungenau. Keine Richtungsangabe.")
      return
    }
    Task {
      let p = try? await CLGeocoder().reverseGeocodeLocation(point).first
      let whereAt = [p?.thoroughfare, p?.subThoroughfare, p?.locality].compactMap { $0 }.joined(
        separator: ", ")
      finish(
        whereAt.isEmpty
          ? "Adresse nicht verfügbar."
          : "Ungefähr \(whereAt), um \(point.timestamp.formatted(date:.omitted,time:.shortened)). Straßenseite unbekannt."
      )
    }
  }
}
struct TripScreen: View {
  @Environment(Book.self) var book
  @State private var draft = Journey()
  @State private var locator = Locator()
  @State private var confirmEnd = false
  @State private var editing = false
  @State private var anchor = ""
  var body: some View {
    @Bindable var bookBinding = book
    Form {
      Section {
        Label(
          "Orientierung ohne Hinderniswarnung. Keine Freigabe zum Queren oder Einsteigen.",
          systemImage: "info.circle")
      }
      if editing || book.data.trip.destination.isEmpty {
        Section("Reise planen") {
          if !book.data.places.isEmpty {
            Menu("Gespeicherten Ort auswählen") {
              ForEach(book.data.places) { place in
                Button(place.title) {
                  draft.destination = place.name
                  draft.detail = place.detail
                  draft.placeID = place.id
                }
              }
            }
          }
          Text(
            "Nur das Ziel ist erforderlich. Ein Ortszusatz wie Nord unterscheidet gleichnamige Ziele."
          ).font(.subheadline)
          Entry("Ziel", $draft.destination, titled: true)
          Entry(
            "Ortszusatz", Binding(get: { draft.detail ?? "" }, set: { draft.detail = $0 }),
            titled: true)
          Entry("Zwischenhalt oder Eingang", $draft.via, titled: true)
          Entry("Linie oder Zug", $draft.line, titled: true)
          Entry("Fahrtrichtung", $draft.direction, titled: true)
          if editing && book.data.alarms.contains(where: { $0.journey }) {
            Text("Reisewecker bleiben beim Ändern erhalten. Bitte prüfe die Zeiten.")
          }
          Button("Reise speichern") {
            draft.destination = draft.destination.cleaned
            draft.detail = draft.detail?.cleaned
            draft.placeID = book.data.matching(draft.destination, detail: draft.detail ?? "")?.id
            if book.data.trip.destination != draft.destination
              || book.data.trip.detail != draft.detail
            {
              book.overrideShopping = false
              locator.result = ""
              draft.anchor = ""
              draft.confirmed = nil
              anchor = ""
            }
            book.data.trip = draft
            book.update("Reise gespeichert. \(draft.brief)")
            editing = false
          }.disabled(draft.destination.cleaned.isEmpty)
          if editing { Button("Abbrechen") { editing = false } }
        }
      } else {
        let trip = book.data.trip
        Section(trip.paused ? "Pausiert" : "Dein Plan") {
          Text(trip.brief).font(.title2.bold())
          Button("Plan vorlesen") { book.say(trip.brief, force: true) }
          Text("Pause unterbricht die Standortabfrage. Zeitliche Erinnerungen bleiben aktiv.")
          Button(trip.paused ? "Fortsetzen" : "Pause") {
            book.data.trip.paused.toggle()
            locator.busy = false
            locator.callback = nil
            locator.result = ""
            book.update(
              book.data.trip.paused
                ? "Reise pausiert" : "Bitte Standort und Richtung neu prüfen. \(trip.brief)")
          }
          if !trip.paused {
            if let url = URL(string: "https://maps.apple.com/")?.appending(queryItems: [
              URLQueryItem(
                name: "daddr",
                value: [trip.destination, trip.detail ?? ""].joined(separator: " ").cleaned)
            ]) {
              Link("Ziel an Apple Karten übergeben", destination: url)
            }
            Row("Abfahrt oder Ausstieg nach Uhrzeit", "bell", .alerts)
            Row("Aushang oder Eingang lesen", "text.viewfinder", .read)
          }
          Button("Reise ändern") {
            locator.busy = false
            locator.callback = nil
            draft = trip
            editing = true
          }
        }
        Section("Wo bin ich?") {
          if !locator.result.isEmpty { Text(locator.result) }
          Button("Adresse über Apple abfragen") {
            locator.callback = { value in
              let saved = book.data.trip
              if let date = saved.confirmed {
                book.say(
                  value + " Zuletzt von dir bestätigt am " + date.formatted() + ": " + saved.anchor)
              } else {
                book.say(value + " Kein eigener Orientierungspunkt gespeichert.")
              }
            }
            locator.start()
          }.disabled(locator.busy || trip.paused)
          if let date = trip.confirmed {
            Text("Zuletzt von dir bestätigt · \(date.formatted())")
            Text(trip.anchor).bold()
          }
          Entry("Orientierungspunkt", $anchor)
          Button("Punkt bestätigen") {
            book.data.trip.anchor = anchor.cleaned
            book.data.trip.confirmed = .now
            book.update("Punkt gespeichert")
            anchor = ""
          }.disabled(anchor.cleaned.isEmpty)
        }
        Section("Wissen zum Ziel") {
          if let id = trip.placeID {
            Button("Was weißt du über diesen Ort?") {
              book.say(book.data.briefing(at: id, now: .now, plan: trip.via), force: true)
            }
          }
          TimelineView(.periodic(from: .now, by: 30)) { tick in
            ForEach(book.data.currentNotes(at: tick.date)) { note in
              Text(note.summary)
            }
          }
          Row("Angaben verwalten", "bookmark", .notes)
        }
        Button("Reise beenden", role: .destructive) { confirmEnd = true }
      }
    }
    // A long form can leave the saved destination above the visible area.
    .id(editing || book.data.trip.destination.isEmpty)
    .navigationTitle("Unterwegs")
    .sheet(item: $bookBinding.suggestion) { note in
      NavigationStack {
        MemoryEditor(draft: note)
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button("Verwerfen") { book.suggestion = nil }
            }
          }
      }
    }
    .onDisappear {
      locator.callback = nil
      locator.busy = false
    }
    .alert("Reise und zugehörige Zeitpläne löschen?", isPresented: $confirmEnd) {
      Button("Beenden", role: .destructive) {
        locator.callback = nil
        locator.busy = false
        book.endTrip()
        draft = Journey()
        anchor = ""
        locator.result = ""
      }
      Button("Abbrechen", role: .cancel) {}
    }
  }
}
