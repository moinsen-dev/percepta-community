import AVFoundation
import SwiftUI
import WebRTC

private struct Access {
  let host: URL
  let pass: String
  init?(_ address: String, _ pass: String) {
    guard let host = URL(string: address.cleaned), host.scheme == "https", host.host != nil,
      host.user == nil, host.password == nil, host.query == nil, host.fragment == nil,
      !pass.cleaned.lowercased().hasPrefix("sk-"), pass.cleaned.count >= 24
    else { return nil }
    self.host = host
    self.pass = pass.cleaned
  }
  func call(_ route: String, _ payload: [String: Any]? = nil) async throws -> [String: Any] {
    var request = URLRequest(url: host.appending(path: route), timeoutInterval: 22)
    request.setValue("Bearer " + pass, forHTTPHeaderField: "Authorization")
    if let payload {
      request.httpMethod = "POST"
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: payload)
    }
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    let (data, response) = try await session.data(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200,
      let body = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { throw URLError(.badServerResponse) }
    return body
  }
}

@MainActor @Observable private final class Call {
  var running = false
  var status = ""
  var seconds = 0
  var pending = false
  var connected = false
  private var task: Task<Void, Never>?
  private var current: String?
  private var peer: RTCPeerConnection?
  private var capture: RTCCameraVideoCapturer?
  private var access: Access?
  private var factory: RTCPeerConnectionFactory?
  func check(_ server: Access) async {
    do {
      let balance = try await server.call("balance")
      seconds = balance["seconds"] as? Int ?? 0
      pending = balance["pending"] as? Bool ?? true
      status =
        pending
        ? "Abrechnung offen. Keine weitere Sitzung möglich." : "Noch \(seconds) Sekunden verfügbar."
    } catch {
      status = "Guthaben nicht abrufbar. Die lokale Hilfe bleibt verfügbar."
      seconds = 0
    }
  }
  func begin(_ server: Access, duration: Int) {
    guard !running && !pending && seconds >= duration else { return }
    let id = UUID().uuidString
    current = id
    running = true
    status = "Verbindung wird vorbereitet"
    task = Task {
      do {
        guard await AVCaptureDevice.requestAccess(for: .video),
          await AVAudioApplication.requestRecordPermission(),
          let device = RTCCameraVideoCapturer.captureDevices().first(where: { $0.position == .back }
          ),
          let format = RTCCameraVideoCapturer.supportedFormats(for: device).filter({
            $0.videoSupportedFrameRateRanges.contains {
              $0.minFrameRate <= 15 && $0.maxFrameRate >= 15
            }
          }).min(by: {
            abs(Int($0.formatDescription.dimensions.width) - 640)
              < abs(Int($1.formatDescription.dimensions.width) - 640)
          })
        else {
          throw URLError(.cannotDecodeRawData)
        }
        try Task.checkCancellation()
        let factory = RTCPeerConnectionFactory(
          encoderFactory: RTCDefaultVideoEncoderFactory(),
          decoderFactory: RTCDefaultVideoDecoderFactory())
        self.factory = factory
        let config = RTCConfiguration()
        config.sdpSemantics = .unifiedPlan
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        guard let pc = factory.peerConnection(with: config, constraints: constraints, delegate: nil)
        else { throw URLError(.cannotConnectToHost) }
        peer = pc
        let source = factory.videoSource()
        let cam = RTCCameraVideoCapturer(delegate: source)
        capture = cam
        let audio = factory.audioTrack(withTrackId: "mic")
        let video = factory.videoTrack(with: source, trackId: "rear")
        audio.isEnabled = false
        video.isEnabled = false
        pc.add(audio, streamIds: ["percepta"])
        pc.add(video, streamIds: ["percepta"])
        let offer = try await pc.offer(for: constraints)
        try await pc.setLocalDescription(offer)
        try Task.checkCancellation()
        access = server
        let response = try await server.call(
          "start", ["id": id, "seconds": duration, "sdp": offer.sdp])
        try Task.checkCancellation()
        guard let sdp = response["sdp"] as? String else { throw URLError(.badServerResponse) }
        try await pc.setRemoteDescription(RTCSessionDescription(type: .answer, sdp: sdp))
        try Task.checkCancellation()
        try await cam.startCapture(with: device, format: format, fps: 15)
        try Task.checkCancellation()
        audio.isEnabled = true
        video.isEnabled = true
        let start = ContinuousClock.now
        while start.duration(to: .now) < .seconds(duration) {
          try Task.checkCancellation()
          let elapsed = Int(start.duration(to: .now).components.seconds)
          if pc.connectionState == .connected {
            if !connected {
              UIAccessibility.post(notification: .announcement, argument: "Livehilfe verbunden")
            }
            connected = true
            status = "Live · noch höchstens \(duration - elapsed) Sekunden"
            if elapsed == duration - 10 {
              UIAccessibility.post(notification: .announcement, argument: "Noch zehn Sekunden")
            }
          } else if connected || elapsed >= 10 || pc.connectionState == .failed {
            throw URLError(.networkConnectionLost)
          }
          try await Task.sleep(for: .seconds(1))
        }
        end("Zeitlimit erreicht")
      } catch {
        if current == id { end("Keine Verbindung. Bitte Netzwerk, Kamera und Mikrofon prüfen.") }
      }
    }
  }
  func end(_ message: String = "Livehilfe beendet") {
    guard let id = current else { return }
    task?.cancel()
    task = nil
    current = nil
    peer?.senders.forEach { $0.track?.isEnabled = false }
    capture?.stopCapture(completionHandler: {})
    capture = nil
    peer?.close()
    peer = nil
    factory = nil
    connected = false
    running = false
    status = message
    seconds = 0
    UIAccessibility.post(notification: .announcement, argument: message)
    if let server = access {
      Task { _ = try? await server.call("stop", ["id": id]) }
    }
    access = nil
  }
}
struct LiveScreen: View {
  @Environment(Book.self) private var book
  @Environment(\.scenePhase) private var phase
  @State private var address = ""
  @State private var token = ""
  @State private var call = Call()
  @State private var duration = 60
  @State private var consent = false
  var body: some View {
    Form {
      Section {
        if !call.status.isEmpty { Text(call.status).font(.headline) }
        if call.running {
          Button("Sofort beenden", role: .destructive) { call.end() }.font(.title2.bold())
        } else {
          Text(
            "Livehilfe liest mit dir Schilder und Packungen im Stand. Keine Gehführung. Dafür brauchst du einen eingerichteten Zugang. Ohne Zugang entstehen keine Kosten."
          )
          Row("Stattdessen lokal lesen", "text.viewfinder", .read)
        }
      }
      if !call.running {
        Section("Zugang deines Anbieters") {
          TextField("HTTPS-Adresse", text: $address).textInputAutocapitalization(.never)
            .keyboardType(.URL).autocorrectionDisabled()
          SecureField("Zugangscode", text: $token)
          Text(
            "Adresse und Code erhältst du vom Betreiber der Livehilfe. Keinen API-Schlüssel eingeben."
          ).font(
            .footnote)
          Button("Guthaben prüfen") {
            if let server = Access(address, token) {
              Task { await call.check(server) }
            } else {
              book.error =
                "HTTPS-Adresse und gültigen Zugangscode eintragen. Keinen OpenAI-Schlüssel verwenden."
            }
          }
        }
        if call.seconds > 0 && !call.pending {
          Section {
            Picker("Zeitlimit", selection: $duration) {
              ForEach([30, 60, 120], id: \.self) { Text("\($0) Sekunden").tag($0) }
            }
            Button("Livehilfe anfragen") { consent = true }.disabled(duration > call.seconds)
          } footer: {
            Text("Abrechnung aus dem Zeitkonto, keine private Nachzahlung.")
          }
        }
      }
    }.navigationTitle("Livehilfe")
      .onChange(of: address) { call.seconds = 0 }
      .onChange(of: token) { call.seconds = 0 }
      .alert("Kamera und Mikrofon freigeben?", isPresented: $consent) {
        Button("Jetzt übertragen") {
          if let server = Access(address, token) {
            book.voice.stop()
            call.begin(server, duration: duration)
          }
        }
        Button("Abbrechen", role: .cancel) {}
      } message: {
        Text(
          "OpenAI erhält bis zu \(duration) Sekunden Bild und Ton. Das Zeitkonto trägt die Kosten. Keine privaten Dokumente oder unbeteiligten Personen zeigen."
        )
      }
      .onDisappear { call.end() }
      .onChange(of: phase) { _, state in if state == .background { call.end() } }
      .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification))
    { event in
      if event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
        == AVAudioSession.InterruptionType.began.rawValue
      {
        call.end()
      }
    }
  }
}
