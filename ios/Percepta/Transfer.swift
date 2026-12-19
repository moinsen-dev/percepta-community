import SwiftUI
import UniformTypeIdentifiers

struct Archive: FileDocument {
  static var readableContentTypes: [UTType] { [.data] }
  let bytes: Data
  init(_ bytes: Data) { self.bytes = bytes }
  init(configuration: ReadConfiguration) throws {
    guard let value = configuration.file.regularFileContents else {
      throw CocoaError(.fileReadCorruptFile)
    }
    bytes = value
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: bytes)
  }
}
struct MemoryTransfer: View {
  @Environment(Book.self) var book
  @State private var ids = Set<UUID>()
  @State private var code = ""
  @State private var input = ""
  @State private var stored: Archive?
  @State private var saving = false
  @State private var loading = false
  @State private var incoming = [Note]()
  @State private var message = ""
  var body: some View {
    Form {
      if !message.isEmpty { Text(message).accessibilityAddTraits(.isHeader) }
      Section("Altes iPhone · Auswahl") {
        Text(
          "Wähle die Angaben für die Datei. Danach bekommst du den Schlüssel für das neue iPhone.")
        ForEach(book.data.notes.filter { $0.valid(.now) }) { n in
          Toggle(
            [n.location.title, n.topic ?? "", n.text, n.origin.rawValue].filter { !$0.isEmpty }
              .joined(separator: " · "),
            isOn: Binding(
              get: { ids.contains(n.id) },
              set: { on in if on { ids.insert(n.id) } else { ids.remove(n.id) } }))
        }
        Button("Verschlüsselte Datei erstellen") {
          do {
            let (bytes, key) = try Transfer.seal(book.data.notes.filter { ids.contains($0.id) })
            stored = Archive(bytes)
            code = key
            saving = true
          } catch { message = "Auswahl prüfen. Keine Datei erstellt." }
        }.disabled(ids.isEmpty || !code.isEmpty)
      }
      if !code.isEmpty {
        Section("Schlüssel für diese Datei") {
          Text(
            "Getrennt von der Datei übertragen. Ohne diesen Schlüssel ist die Datei nicht lesbar. Beim Verlassen verschwindet er."
          )
          Text(code).font(.body.monospaced()).textSelection(.enabled).privacySensitive()
          Button("Schlüssel kopieren") {
            UIPasteboard.general.setItems(
              [[UTType.plainText.identifier: code]],
              options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(90)])
          }
          Button("Schlüssel ausblenden") {
            code = ""
            stored = nil
          }
        }
      }
      Section("Neues iPhone · Einlesen") {
        Text("Gib den Schlüssel vom alten iPhone ein und wähle danach die Datei.")
        SecureField("Übertragungsschlüssel", text: $input).autocorrectionDisabled()
          .textInputAutocapitalization(.never)
        Button("Datei auswählen") {
          incoming = []
          loading = true
        }.disabled(input.cleaned.isEmpty)
        if !incoming.isEmpty {
          Text("Bitte alle Angaben und Quellen prüfen. Importiere nur eigene Dateien.")
          ForEach(incoming) { Text($0.location.title + " · " + $0.summary) }
          Button("Geprüfte Angaben übernehmen") {
            if book.remember(incoming) {
              incoming = []
              message = "Angaben übernommen."
            }
          }
          Button("Verwerfen") { incoming = [] }
        }
      }
    }.navigationTitle("Gerätewechsel")
      .fileExporter(
        isPresented: $saving, document: stored, contentType: .data, defaultFilename: "Percepta.bin"
      ) { result in
        switch result {
        case .success: message = "Datei gespeichert. Sichere den Schlüssel separat."
        case .failure:
          message = "Datei konnte nicht gespeichert werden."
          code = ""
        }
        stored = nil
      }
      .fileImporter(isPresented: $loading, allowedContentTypes: [.data]) { result in
        defer { input = "" }
        do {
          let url = try result.get()
          let access = url.startAccessingSecurityScopedResource()
          defer { if access { url.stopAccessingSecurityScopedResource() } }
          guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size <= 8_000_000
          else { throw CocoaError(.fileReadTooLarge) }
          incoming = try Transfer.open(Data(contentsOf: url), code: input)
          message = "Datei entschlüsselt. Noch nichts gespeichert."
        } catch { message = "Datei, Schlüssel oder Gültigkeit prüfen. Nichts übernommen." }
      }
  }
}
