import Foundation

extension Book {
  var activeShop: UUID? { shoppingPlaceID ?? (data.trip.paused ? nil : data.trip.placeID) }
  var shoppingFocus: Focus {
    guard !overrideShopping, let id = activeShop else { return .normal }
    let preferences = Set(
      data.notes.filter { $0.placeID == id && $0.valid(.now) && $0.origin == .preference }
        .compactMap(\.focus).filter {
          $0 != .normal
        })
    return preferences.count == 1 ? preferences.first! : .normal
  }
  var shortAnswers: Bool {
    switch shoppingFocus {
    case .loud: return false
    case .normal: return data.quiet
    default: return true
    }
  }
  @discardableResult func remember(_ changes: [Note], replacing: UUID? = nil) -> Bool {
    guard !changes.isEmpty else { return false }
    var next = data
    if let replacing {
      guard next.notes.contains(where: { $0.id == replacing }) else {
        error = "Eintrag nicht mehr verfügbar."
        return false
      }
      next.notes.removeAll { $0.id == replacing }
    }
    for var n in changes {
      guard n.valid(.now), !next.notes.contains(where: { $0.id == n.id }) else {
        error = "Angabe ungültig, abgelaufen oder bereits vorhanden. Nichts übernommen."
        return false
      }
      if let existing = next.matching(n.place, detail: n.detail ?? "") {
        if let supplied = n.placeID, supplied != existing.id {
          error = "Gleichnamiger Ort mit anderer Kennung. Bitte Ortszusatz prüfen."
          return false
        }
        n.placeID = existing.id
      } else if let id = n.placeID, let other = next.places.first(where: { $0.id == id }),
        other != n.location
      {
        error = "Ortskennung widerspricht dem gespeicherten Ort."
        return false
      } else if n.placeID == nil {
        let same =
          next.trip.destination.cleaned.caseInsensitiveCompare(n.place.cleaned) == .orderedSame
          && (next.trip.detail ?? "").cleaned.caseInsensitiveCompare((n.detail ?? "").cleaned)
            == .orderedSame
        n.placeID = (same ? next.trip.placeID : nil) ?? UUID()
      }
      next.notes.insert(n, at: 0)
    }
    return commitMemory(next, "Angaben gespeichert")
  }
  @discardableResult func forget(_ ids: Set<UUID>, place: UUID? = nil) -> Bool {
    var next = data
    next.notes.removeAll { ids.contains($0.id) || (place != nil && $0.placeID == place) }
    if let place, next.trip.placeID == place {
      next.trip = Journey()
    }
    let alarms =
      data.trip.placeID != nil && data.trip.placeID == place ? data.alarms.filter(\.journey) : []
    next.alarms.removeAll { alarms.map(\.id).contains($0.id) }
    guard commitMemory(next, "Vergessen") else { return false }
    for alarm in alarms { cancel(alarm) }
    if shoppingPlaceID == place { shoppingPlaceID = nil }
    suggestion = nil
    return true
  }
  private func commitMemory(_ next: Journal, _ message: String) -> Bool {
    let original = data
    data = next
    guard save() else {
      data = original
      return false
    }
    voice.interruptForMemoryChange()
    last = ""
    overrideShopping = false
    say(message)
    return true
  }
}
