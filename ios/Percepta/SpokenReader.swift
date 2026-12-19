import AVFoundation
import CoreImage
import UIKit

final class StillCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable
{
  private let queue = DispatchQueue(label: "Percepta.Foto")
  private var session: AVCaptureSession?
  private var pending: CheckedContinuation<CGImage?, Never>?
  private var count = 0
  func cancel() { queue.async { self.finish(nil) } }
  private func finish(_ image: CGImage?) {
    session?.stopRunning()
    session = nil
    pending?.resume(returning: image)
    pending = nil
  }
  func frame() async -> CGImage? {
    await withCheckedContinuation { continuation in
      queue.async {
        self.finish(nil)
        self.pending = continuation
        let session = AVCaptureSession()
        session.sessionPreset = .hd1920x1080
        let output = AVCaptureVideoDataOutput()
        guard
          let camera = AVCaptureDevice.default(
            .builtInWideAngleCamera, for: .video, position: .back),
          let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input)
        else {
          self.finish(nil)
          return
        }
        session.addInput(input)
        guard session.canAddOutput(output) else {
          self.finish(nil)
          return
        }
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: self.queue)
        self.session = session
        self.count = 0
        self.queue.asyncAfter(deadline: .now() + 6) { [weak self = self, weak session] in
          if let self, let session, self.session === session { self.finish(nil) }
        }
        session.startRunning()
      }
    }
  }
  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard session?.outputs.first === output, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer)
    else { return }
    count += 1
    guard count >= 14 else { return }
    let image = CIImage(cvPixelBuffer: pixels).oriented(.right)
    finish(CIContext().createCGImage(image, from: image.extent))
  }
}

extension Conversation {
  func focusText(_ field: String, _ lines: [String]) -> String {
    let pattern: String
    switch field {
    case "preis", "beträge": pattern = #"€|\bEUR(O)?\b|\d+[,.]\d\d\b"#
    case "datum", "fristen": pattern = #"\d{1,2}[./-]\d{1,2}|haltbar|bis zum|frist|fällig"#
    case "allergene", "legende":
      pattern = "allergen|spuren|enthält|legende|gluten|milch|nüsse|soja|weizen|sesam|laktose"
    default: pattern = "sorte|variante|geschmack|mild|scharf|naturell|natur|ungesüßt|fett|%"
    }
    let found = lines.filter {
      $0.range(of: pattern, options: [.caseInsensitive, .regularExpression]) != nil
    }
    let warning =
      field == "allergene" || field == "legende"
      ? "Nur Texttreffer. Keine Aussage zur Verträglichkeit." : "Zuordnung unklar."
    return (found.isEmpty ? "Kein eindeutiger Treffer." : found.joined(separator: ". ")) + " "
      + warning
  }
  func readCommand(_ raw: String, _ w: String) async -> Bool {
    let describe = ["was siehst du", "beschreibe das bild", "welche farbe", "umgebung beschreiben"]
      .contains(w)
    let example = w == "lesebeispiel"
    let compare = [
      "anzeige vergleichen", "aushang prüfen", "plan vergleichen", "was hat sich geändert",
    ].contains(w)
    let more = w == "nächste seite"
    if describe || compare || example || more
      || [
        "vorlesen", "foto lesen", "brief lesen", "text lesen", "produkt lesen", "foto wiederholen",
        "schild lesen", "bon lesen", "was steht hier", "karte lesen", "speisekarte lesen",
        "aushang lesen", "rechnung lesen", "etikett lesen", "etagenplan lesen", "eingang lesen",
      ].contains(w)
    {
      let ticket = session
      if !more { clearPicture() }
      busy = true
      defer { if session == ticket { busy = false } }
      let image: CGImage?
      if example {
        image =
          UIGraphicsImageRenderer(size: CGSize(width: 650, height: 310)).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 650, height: 310))
            ("Apfelsaft\nSumme 3,50 Euro" as NSString).draw(
              at: CGPoint(x: 40, y: 40),
              withAttributes: [
                .font: UIFont.systemFont(ofSize: 50), .foregroundColor: UIColor.black,
              ])
          }.cgImage
      } else {
        guard await AVCaptureDevice.requestAccess(for: .video), ticket == session else {
          if ticket == session { say("Kamera gesperrt. Sag Lesebeispiel zum Üben.") }
          return true
        }
        image = await capture.frame()
      }
      guard ticket == session else { return true }
      guard let image else {
        say("Kein Foto. Sag Foto wiederholen.")
        return true
      }
      let origin =
        example
        ? "Gedrucktes Übungsbeispiel, lokal erkannt."
        : "Lokales Einzelbild von " + Date().formatted(date: .omitted, time: .standard)
          + ". Keine laufende Beobachtung."
      do {
        if describe {
          let answer = try await LocalReader.describe(image, question: raw)
          if ticket == session { say("Momentaufnahme. " + answer, from: origin) }
        } else {
          let lines = try await Task.detached { try LocalReader.lines(in: image) }.value
          guard ticket == session else { return true }
          guard !lines.isEmpty else {
            say("Kein lesbarer Text. Halte das iPhone ruhig und sag Foto wiederholen.")
            return true
          }
          if compare {
            say(book.data.compareObservation(lines), from: origin)
            return true
          }
          guard pages.count < 30 else {
            say("Dreißig Seiten erreicht. Sag Seiten löschen für einen neuen Stapel.")
            return true
          }
          pages.append(lines)
          page = pages.count - 1
          line = 0
          if w == "produkt lesen" && book.shoppingFocus == .price {
            say(focusText("preis", lines), from: origin)
            return true
          }
          say(
            "Seite \(page+1). " + lines.prefix(3).joined(separator: ". ")
              + (lines.count > 3 ? ". Sag weiter für mehr." : ""), from: origin)
          line = min(2, lines.count - 1)
        }
      } catch {
        if ticket == session {
          say(
            describe
              ? "Lokale Bildbeschreibung fehlt. Foto lesen versucht nur Text."
              : "Lesen fehlgeschlagen. Sag Foto wiederholen.")
        }
      }
      return true
    }
    guard pages.indices.contains(page) else { return false }
    if ["preis", "datum", "allergene", "beträge", "variante", "fristen", "legende"].contains(w) {
      say(focusText(w, pages[page]), from: "Lokaler Lesetext. Zuordnung zum Produkt unbestätigt.")
      return true
    }
    if w == "seiten löschen" {
      clearPicture()
      say("Lesetext gelöscht.")
      return true
    }
    if w == "vorherige seite" || w.hasPrefix("seite ") {
      let target = w == "vorherige seite" ? page - 1 : (Int(w.dropFirst(6)) ?? 0) - 1
      guard pages.indices.contains(target) else {
        say("Seite fehlt.")
        return true
      }
      page = target
      line = 0
    } else if ["weiter", "nächste zeile"].contains(w) {
      line += 1
    } else if w == "vorherige zeile" {
      line = max(0, line - 1)
    } else if w.hasPrefix("zeile ") {
      line = (Int(w.dropFirst(6)) ?? 1) - 1
    } else if w == "ganze seite" {
      say(pages[page].joined(separator: ". "), from: "Lokaler Lesetext.")
      return true
    } else if w.hasPrefix("finde ") || w == "summe" {
      let search = w == "summe" ? w : String(w.dropFirst(6))
      guard
        let index = pages[page].firstIndex(where: { $0.localizedCaseInsensitiveContains(search) })
      else {
        say("Auf dieser Seite nicht gefunden.")
        return true
      }
      line = index
    } else {
      return false
    }
    let rows = pages[page]
    guard rows.indices.contains(line) else {
      line = rows.count - 1
      say("Keine weitere Zeile. Sag nächste Seite für ein neues Foto.")
      return true
    }
    say("Zeile \(line+1). " + rows[line], from: "Lokaler Lesetext, Seite \(page+1).")
    return true
  }
}
