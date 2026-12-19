import AVFoundation
import SwiftUI
import WebRTC

struct Access {
  static let provisioned: Access? = {
    guard
      let url = Bundle.main.url(
        forResource: "PrivateEndpoint", withExtension: "txt", subdirectory: "Configuration"),
      let value = try? String(contentsOf: url, encoding: .utf8),
      let host = URL(string: value.cleaned), host.scheme == "https",
      host.host?.hasSuffix(".ts.net") == true
    else { return nil }
    return Access(privateHost: host)
  }()
  private init(privateHost: URL) {
    host = privateHost
    pass = ""
  }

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
    if pass.isEmpty {
      request.setValue("ios", forHTTPHeaderField: "X-Percepta")
    } else {
      request.setValue("Bearer " + pass, forHTTPHeaderField: "Authorization")
    }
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

final class LiveEvents: NSObject, RTCDataChannelDelegate {
  let receive: @Sendable (String, String) -> Void
  init(_ receive: @escaping @Sendable (String, String) -> Void) { self.receive = receive }
  func dataChannelDidChangeState(_ dataChannel: RTCDataChannel) {}
  func dataChannel(_ dataChannel: RTCDataChannel, didReceiveMessageWith buffer: RTCDataBuffer) {
    guard let e = try? JSONSerialization.jsonObject(with: buffer.data) as? [String: Any],
      let kind = e["type"] as? String
    else { return }
    receive(kind, e["delta"] as? String ?? "")
  }
}
@MainActor @Observable final class Call {
  var server: Access? = Access.provisioned
  var video = false
  var caption = ""
  var onEnd: ((String) -> Void)?
  private var channel: RTCDataChannel?
  private var events: LiveEvents?
  private var heard = ""
  private var lastFragment = Date.distantPast
  var localRequested = false
  var remaining = 0
  func consume(_ kind: String, _ delta: String) {
    if kind == "session.closed" {
      end("Livegespräch beendet.")
      return
    }
    if kind == "session.output_transcript.delta" { caption = String((caption + delta).suffix(450)) }
    if kind == "session.input_transcript.delta" {
      if Date.now.timeIntervalSince(lastFragment) > 2 { heard = "" }
      lastFragment = .now
      heard = String((heard + delta).suffix(250))
      if Self.localRequested(heard) {
        localRequested = true
        end()
        return
      }
      if Self.stopRequested(heard) { end("Live beendet. Mikrofon und Kamera aus.") }
    }
  }
  static func localRequested(_ input: String) -> Bool {
    let words = input.lowercased().split(whereSeparator: { !$0.isLetter }).joined(separator: " ")
    return ["percepta lokal", "perzepta lokal", "zurück zum sprachmodus", "zurück zu percepta"]
      .contains { words == $0 || words.hasSuffix(" " + $0) }
  }
  static func stopRequested(_ input: String) -> Bool {
    let words = input.lowercased().split(whereSeparator: { !$0.isLetter }).joined(separator: " ")
    return ["stopp", "stop", "ruhe", "live beenden", "live aus", "gespräch beenden", "kamera aus"]
      .contains { words == $0 || words.hasSuffix(" " + $0) }
  }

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
      guard !running else { return }
      seconds = balance["seconds"] as? Int ?? 0
      pending = balance["pending"] as? Bool ?? true
      status =
        pending
        ? "Abrechnung offen. Keine weitere Sitzung möglich." : "Noch \(seconds) Sekunden verfügbar."
    } catch {
      guard !running else { return }
      status = "Guthaben nicht abrufbar. Die lokale Hilfe bleibt verfügbar."
      seconds = 0
    }
  }
  func begin(_ server: Access, duration: Int, video: Bool = true) {
    guard !running && !pending && seconds >= duration else { return }
    localRequested = false
    self.video = video
    caption = ""
    heard = ""
    remaining = duration
    let id = UUID().uuidString
    current = id
    running = true
    status = "Verbindung wird vorbereitet"
    task = Task {
      do {
        guard await AVAudioApplication.requestRecordPermission() else {
          throw URLError(.userAuthenticationRequired)
        }
        try Task.checkCancellation()
        if video {
          guard await AVCaptureDevice.requestAccess(for: .video) else {
            throw URLError(.userAuthenticationRequired)
          }
        }
        try Task.checkCancellation()
        let settings = RTCAudioSessionConfiguration.webRTC()
        settings.categoryOptions.formUnion([.defaultToSpeaker, .allowBluetoothHFP])
        RTCAudioSessionConfiguration.setWebRTC(settings)
        let factory = RTCPeerConnectionFactory(
          encoderFactory: RTCDefaultVideoEncoderFactory(),
          decoderFactory: RTCDefaultVideoDecoderFactory(), audioDevice: nil)
        self.factory = factory
        let config = RTCConfiguration()
        config.sdpSemantics = .unifiedPlan
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        guard let pc = factory.peerConnection(with: config, constraints: constraints, delegate: nil)
        else { throw URLError(.cannotConnectToHost) }
        peer = pc
        let audio = factory.audioTrack(withTrackId: "mic")
        audio.isEnabled = false
        pc.add(audio, streamIds: ["percepta"])
        var cameraTrack: RTCVideoTrack?
        if video {
          guard
            let device = RTCCameraVideoCapturer.captureDevices().first(where: {
              $0.position == .back
            }),
            let format = RTCCameraVideoCapturer.supportedFormats(for: device).filter({
              $0.videoSupportedFrameRateRanges.contains {
                $0.minFrameRate <= 15 && $0.maxFrameRate >= 15
              }
            }).min(by: {
              abs(Int($0.formatDescription.dimensions.width) - 640)
                < abs(Int($1.formatDescription.dimensions.width) - 640)
            })
          else { throw URLError(.cannotDecodeRawData) }
          let source = factory.videoSource()
          let cam = RTCCameraVideoCapturer(delegate: source)
          capture = cam
          let track = factory.videoTrack(with: source, trackId: "rear")
          track.isEnabled = false
          cameraTrack = track
          pc.add(track, streamIds: ["percepta"])
          try await cam.startCapture(with: device, format: format, fps: 15)
          try Task.checkCancellation()
        }
        let receiver = LiveEvents { [weak self = self] kind, delta in
          Task { @MainActor in
            guard let self, self.current == id else { return }
            self.consume(kind, delta)
          }
        }
        events = receiver
        guard
          let dc = pc.dataChannel(
            forLabel: "oai-events", configuration: RTCDataChannelConfiguration())
        else { throw URLError(.cannotConnectToHost) }
        channel = dc
        dc.delegate = receiver
        let offer = try await pc.offer(for: constraints)
        try await pc.setLocalDescription(offer)
        try Task.checkCancellation()
        let start = ContinuousClock.now
        access = server
        let response = try await server.call(
          "start",
          [
            "id": id, "seconds": duration, "sdp": offer.sdp, "video": video,
            "voice": UserDefaults.standard.string(forKey: "liveVoice") ?? "nuri",
          ])
        try Task.checkCancellation()
        guard let sdp = response["sdp"] as? String else { throw URLError(.badServerResponse) }
        try await pc.setRemoteDescription(RTCSessionDescription(type: .answer, sdp: sdp))
        try Task.checkCancellation()
        audio.isEnabled = true
        cameraTrack?.isEnabled = true

        while start.duration(to: .now) < .seconds(duration) {
          try Task.checkCancellation()
          let elapsed = Int(start.duration(to: .now).components.seconds)
          if pc.connectionState == .connected {
            if !connected {
              UIAccessibility.post(notification: .announcement, argument: "Livehilfe verbunden")
            }
            remaining = max(0, duration - elapsed)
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
    channel?.close()
    channel = nil
    events = nil
    caption = ""
    heard = ""
    peer?.close()
    peer = nil
    factory = nil
    connected = false
    running = false
    status = message
    seconds = 0
    UINotificationFeedbackGenerator().notificationOccurred(.warning)
    if let server = access {
      Task {
        _ = try? await server.call("stop", ["id": id])
        try? await Task.sleep(for: .seconds(1))
        guard !self.running else { return }
        await self.check(server)
      }
    }
    access = nil
    onEnd?(message)
  }
}
