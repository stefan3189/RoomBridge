// Tests without audio hardware, permissions or the Music app. Run with ./test.sh

import AVFoundation
import Foundation

setvbuf(stdout, nil, _IONBF, 0)
var failures = 0
func expect(_ ok: Bool, _ name: String) {
    print(ok ? "  ok    \(name)" : "  FAIL  \(name)")
    if !ok { failures += 1 }
}

func tone(_ amplitude: Float, frames: AVAudioFrameCount = 960) -> AVAudioPCMBuffer {
    let fmt = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
    let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: frames)!
    b.frameLength = frames
    for ch in 0..<2 { for i in 0..<Int(frames) { b.floatChannelData![ch][i] = amplitude * sinf(Float(i) * 2 * .pi * 500 / 48000) } }
    return b
}

/// Sends a raw request; returns what arrives within `seconds`.
func request(_ port: UInt16, _ text: String, seconds: Int) -> Data {
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    defer { close(fd) }
    var tv = timeval(tv_sec: 1, tv_usec: 0)
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
    var on: Int32 = 1   // a closed connection must fail the test, not kill it
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    var a = sockaddr_in()
    a.sin_family = sa_family_t(AF_INET); a.sin_port = port.bigEndian; a.sin_addr.s_addr = inet_addr("127.0.0.1")
    let ok = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
    guard ok == 0 else { return Data() }
    _ = text.withCString { send(fd, $0, strlen($0), 0) }
    var out = Data(), buf = [UInt8](repeating: 0, count: 65536)
    let end = Date().addingTimeInterval(Double(seconds))
    while Date() < end { let n = recv(fd, &buf, buf.count, 0); if n <= 0 { break }; out.append(contentsOf: buf[0..<n]) }
    return out
}

print("Matching apps")
expect(AudioCapture.belongs("com.spotify.client.helper", to: "com.spotify.client"), "helper belongs to its app")
expect(!AudioCapture.belongs("com.spotify.client2", to: "com.spotify.client"), "similar name is another app")

print("Silence")
expect(!EncoderBox.containsSound(tone(0)), "silent buffer")
expect(EncoderBox.containsSound(tone(0.1)), "audible buffer")

print("AppleScript quoting")
expect(MusicApp.quoted("a\"b\\c") == "\"a\\\"b\\\\c\"", "quotes and backslashes are escaped")

print("Volumes stay the same when the selection changes")
/// Imitates Music: changes all volumes at once, and again after a speaker has connected.
final class FakeMusic {
    var volumes = ["a": 20.0, "b": 45.0, "c": 70.0]
    var round = 0, writes = 0
    let lateChange: Int?
    init(lateChange: Int?) { self.lateChange = lateChange; volumes = volumes.mapValues { _ in 60 } }
    func read() -> [Speaker] {
        round += 1
        if round == lateChange { volumes = volumes.mapValues { $0 / 2 } }
        return volumes.map { Speaker(id: $0.key, name: $0.key, kind: "", selected: $0.key != "c", volume: $0.value) }
    }
    func write(_ id: String, _ v: Int) { writes += 1; volumes[id] = Double(v) }
}
for late in [nil, 4] as [Int?] {
    let m = FakeMusic(lateChange: late)
    try MusicApp.holdVolumes(["a": 20, "b": 45], read: m.read, write: m.write, pause: {})
    expect(m.volumes["a"] == 20 && m.volumes["b"] == 45, late == nil ? "restored at once" : "restored after a late change")
}
let calm = FakeMusic(lateChange: nil)
try MusicApp.holdVolumes(["a": 60, "b": 60], read: calm.read, write: calm.write, pause: {})
expect(calm.writes == 0, "nothing is sent when nothing changed")

print("Stream")
let server = StreamServer(token: "secret"), second = StreamServer(token: "other")
try server.start(); try second.start()
expect(server.url != nil && server.url != second.url, "port in use: falls back to a free port")
second.stop()
let port = UInt16(URL(string: server.url!)!.port!)
expect(String(decoding: request(port, "GET / HTTP/1.1\r\n\r\n", seconds: 2), as: UTF8.self).contains("404"), "wrong path gets 404")
expect(String(decoding: request(port, "HEAD /secret/roombridge.aac HTTP/1.1\r\n\r\n", seconds: 2), as: UTF8.self).contains("200 OK"), "HEAD is answered")

let encoder = try AACEncoder(input: tone(0).format) { server.broadcast($0) }
let timer = DispatchSource.makeTimerSource(queue: .global())
timer.schedule(deadline: .now(), repeating: .milliseconds(20))
timer.setEventHandler { encoder.append(tone(0.2)) }
timer.resume()
let reply = request(port, "GET /secret/roombridge.aac HTTP/1.1\r\n\r\n", seconds: 3)
timer.cancel()
let split = reply.range(of: Data("\r\n\r\n".utf8))
expect(split != nil, "stream starts with an HTTP header")
let audio = split.map { Data(reply[$0.upperBound...]) } ?? Data()
expect(audio.count > 5000 && audio.prefix(2) == Data([0xFF, 0xF1]), "body is ADTS audio (\(audio.count) bytes)")
let file = FileManager.default.temporaryDirectory.appendingPathComponent("roombridge-\(UUID()).aac")
try audio.write(to: file)
let decoded = try AVAudioFile(forReading: file)
expect(decoded.fileFormat.sampleRate == 48000 && decoded.length > 48000, "macOS decodes it (\(decoded.length) samples)")
try FileManager.default.removeItem(at: file)
server.stop()
expect(request(port, "GET /secret/roombridge.aac HTTP/1.1\r\n\r\n", seconds: 1).isEmpty, "stopped server is unreachable")

print("Translations")
func keys(_ l: String) -> Set<String> {
    Set((NSDictionary(contentsOfFile: "Resources/\(l).lproj/Localizable.strings") as? [String: String] ?? [:]).keys)
}
expect(!keys("en").isEmpty && keys("en") == keys("nl"), "English and Dutch have the same keys")

print(failures == 0 ? "All tests passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
