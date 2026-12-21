// Connects the parts: capture -> encoder -> local stream -> Music -> speakers.

import AVFoundation
import SwiftUI

/// Holds the current encoder and remembers whether any sound came in. The capture thread
/// uses it, the main thread replaces the encoder.
final class EncoderBox: @unchecked Sendable {
    private let lock = NSLock()
    private var encoder: AACEncoder?
    private var heard = false

    var hasHeardSound: Bool { lock.withLock { heard } }

    func set(_ e: AACEncoder?) {
        lock.withLock { encoder = e; heard = false }
    }

    func append(_ b: AVAudioPCMBuffer) {
        let (e, listen) = lock.withLock { (encoder, !heard) }
        if listen, Self.containsSound(b) { lock.withLock { heard = true } }
        e?.append(b)
    }

    static func containsSound(_ b: AVAudioPCMBuffer) -> Bool {
        guard let samples = b.floatChannelData?[0] else { return true }
        return (0..<Int(b.frameLength) * b.stride).contains { samples[$0] != 0 }
    }
}

@MainActor
final class Bridge: ObservableObject {
    static let shared = Bridge()

    @Published private(set) var running = false
    @Published private(set) var status = String(localized: "Ready to start")
    /// Set when the user can solve the problem in System Settings.
    @Published private(set) var settingsPane: PrivacyPane?
    @Published private(set) var speakers: [Speaker] = []
    @Published private(set) var sources: [SourceApp] = []
    @Published var sourceID: String {
        didSet {
            UserDefaults.standard.set(sourceID, forKey: "sourceID")
            UserDefaults.standard.set(sources.first { $0.id == sourceID }?.name, forKey: "sourceName")
        }
    }
    @AppStorage("muteOnMac") var muteOnMac = true
    /// False until the first successful start; the interface then explains the permissions.
    @AppStorage("hasConnected") private(set) var hasConnected = false

    private let capture = AudioCapture()
    private let server: StreamServer
    private let encoderBox = EncoderBox()
    private var captureFormat: AVAudioFormat?
    private var toneTimer: DispatchSourceTimer?
    private var watchdog: Timer?
    private var refreshing = false
    private var silentTicks = 0
    private var warnedAboutSilence = false
    private var pendingVolume: [String: DispatchWorkItem] = [:]
    /// `--test-tone`: sends a soft test tone instead of an app's sound.
    private let testTone = CommandLine.arguments.contains("--test-tone")

    private init() {
        let defaults = UserDefaults.standard
        // Stable per user: Music may remember the address, so it should not change every time.
        let token = defaults.string(forKey: "streamToken") ?? UUID().uuidString.lowercased()
        defaults.set(token, forKey: "streamToken")
        server = StreamServer(token: token)
        sourceID = defaults.string(forKey: "sourceID") ?? ""
        refreshSources()
        watchdog = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            Task { @MainActor in Bridge.shared.tick() }
        }
        if testTone { DispatchQueue.main.async { self.start() } }
    }

    private func report(_ error: Error) {
        show(error.localizedDescription, pane: (error as? BridgeError)?.pane)
    }

    private func show(_ text: String, pane: PrivacyPane? = nil) {
        status = text
        settingsPane = pane
    }

    private func showPlaying() {
        show(testTone ? String(localized: "Playing the test tone")
                      : String(localized: "\(source?.name ?? "") is playing on your speakers"))
    }

    // MARK: Source app

    var source: SourceApp? { sources.first { $0.id == sourceID } }

    func refreshSources() {
        var list = SourceApp.available()
        // Keep the chosen app in the list while it is closed.
        if !sourceID.isEmpty, !list.contains(where: { $0.id == sourceID }),
           let name = UserDefaults.standard.string(forKey: "sourceName") {
            list.append(SourceApp(id: sourceID, name: name))
        }
        if list != sources { sources = list }
    }

    // MARK: Speakers (always in the background, so the menu stays responsive)

    /// When a window opens: only look for speakers if that does not launch Music or show
    /// a permission dialog the user did not expect.
    func refreshSpeakersIfReady() {
        if hasConnected, MusicApp.isRunning { refreshSpeakers() }
    }

    func refreshSpeakers() {
        guard !refreshing else { return }
        refreshing = true
        MusicApp.async(MusicApp.speakers) { [weak self] result in
            guard let self else { return }
            self.refreshing = false
            switch result {
            case .success(let list): self.speakers = list
            case .failure(let error): self.report(error)
            }
        }
    }

    func toggle(_ speaker: Speaker) {
        var ids = speakers.filter(\.selected).map(\.id)
        if speaker.selected { ids.removeAll { $0 == speaker.id } } else { ids.append(speaker.id) }
        guard !ids.isEmpty else { show(String(localized: "Choose at least one speaker.")); return }
        if let i = speakers.firstIndex(where: { $0.id == speaker.id }) { speakers[i].selected.toggle() }
        let shown = Dictionary(speakers.map { ($0.id, $0.volume) }, uniquingKeysWith: { first, _ in first })
        MusicApp.async({ try MusicApp.selectKeepingVolumes(ids, shown: shown) }) { [weak self] result in
            if case .failure(let error) = result { self?.report(error) }
            self?.refreshSpeakers()
        }
    }

    /// Moves the slider at once, but sends the volume after a short pause.
    func setVolume(_ speaker: Speaker, _ value: Double) {
        guard let i = speakers.firstIndex(where: { $0.id == speaker.id }) else { return }
        speakers[i].volume = value
        pendingVolume[speaker.id]?.cancel()
        let id = speaker.id, volume = Int(value.rounded())
        let work = DispatchWorkItem {
            MusicApp.async({ try MusicApp.setVolume(id, volume) }) { [weak self] result in
                if case .failure(let error) = result { self?.report(error) }
            }
        }
        pendingVolume[speaker.id] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    /// Adds the device type when two speakers share a name.
    func label(for sp: Speaker) -> String {
        speakers.filter { $0.name == sp.name }.count > 1 ? "\(sp.name) (\(sp.kind))" : sp.name
    }

    // MARK: Start and stop

    /// (Re)starts the capture, with a fresh encoder when the audio format changed.
    private func startCapture() throws {
        guard let source else { throw BridgeError(String(localized: "Choose an app first.")) }
        let box = encoderBox
        let fmt = try capture.start(source: source, muteOnMac: muteOnMac) { box.append($0) }
        if captureFormat != fmt {
            box.set(try AACEncoder(input: fmt) { [server] data in server.broadcast(data) })
            captureFormat = fmt
        }
    }

    func start() {
        guard !running else { return }
        do {
            try server.start()
            if testTone { try startTestTone() } else { try startCapture() }
            guard let url = server.url else { return }
            running = true
            silentTicks = 0
            warnedAboutSilence = false
            show(String(localized: "Connecting…"))
            // Wait a moment so the stream already contains audio when Music opens it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self, self.running else { return }
                MusicApp.async({ try MusicApp.play(url: url) }) { [weak self] result in
                    guard let self, self.running else { return }
                    switch result {
                    case .success:
                        self.hasConnected = true
                        self.showPlaying()
                        self.refreshSpeakers()
                    case .failure(let error):
                        // Without Music nothing is audible, so do not keep the app muted.
                        self.stop()
                        self.report(error)
                    }
                }
            }
        } catch {
            stop()
            report(error)
        }
    }

    private func tick() {
        refreshSources()
        guard running, !testTone else { return }
        reconnectIfNeeded()
        checkForSilence()
    }

    /// Reconnects after the source app restarts or the Mac's sound output changes.
    private func reconnectIfNeeded() {
        let now = Set(AudioCapture.processes(of: sourceID))
        if now.isEmpty {
            capture.stop()
            show(String(localized: "\(source?.name ?? "") is closed. Open it again and the sound reconnects by itself."))
            return
        }
        guard now != capture.capturedProcesses || AudioCapture.currentOutputUID() != capture.outputUID else { return }
        do {
            try startCapture()
            showPlaying()
        } catch {
            report(error)
        }
    }

    /// macOS delivers silence, not an error, when audio capture is not allowed.
    private func checkForSilence() {
        if encoderBox.hasHeardSound {
            if warnedAboutSilence { warnedAboutSilence = false; showPlaying() }
            return
        }
        silentTicks = capture.sourceIsPlaying ? silentTicks + 1 : 0
        if silentTicks >= 3, !warnedAboutSilence {
            warnedAboutSilence = true
            show(String(localized: "No sound is coming in. Check that RoomBridge may record system audio, then stop and start again."),
                 pane: .audioCapture)
        }
    }

    func stop() {
        let wasRunning = running
        running = false
        toneTimer?.cancel()
        toneTimer = nil
        capture.stop()
        server.stop()
        encoderBox.set(nil)
        captureFormat = nil
        if wasRunning { MusicApp.queue.async { MusicApp.stop() } }
        show(String(localized: "Stopped"))
    }

    /// On quit: clean up and let Music stop (waits a few seconds at most).
    func shutdown() {
        let wasRunning = running
        stop()
        if wasRunning {
            let done = DispatchSemaphore(value: 0)
            MusicApp.queue.async { done.signal() }
            _ = done.wait(timeout: .now() + 4)
        }
    }

    private func startTestTone() throws {
        let fmt = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        let box = encoderBox
        box.set(try AACEncoder(input: fmt) { [server] data in server.broadcast(data) })
        var phase = 0.0
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "roombridge.tone"))
        t.schedule(deadline: .now(), repeating: .milliseconds(20))
        t.setEventHandler {
            let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 960)!
            buf.frameLength = 960
            for i in 0..<960 {
                let v = Float(sin(phase) * 0.2)
                phase += 2 * .pi * 440 / 48000
                buf.floatChannelData![0][i] = v
                buf.floatChannelData![1][i] = v
            }
            box.append(buf)
        }
        t.resume()
        toneTimer = t
    }
}
