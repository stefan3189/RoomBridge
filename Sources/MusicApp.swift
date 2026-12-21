// Controls the Music app with AppleScript.

import AppKit

struct Speaker: Identifiable, Hashable {
    let id: String          // persistent ID from Music (names are not always unique)
    let name: String
    let kind: String
    var selected: Bool
    var volume: Double      // 0...100
}

enum MusicApp {
    static let bundleID = "com.apple.Music"

    static var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// All AppleScript commands run here, never on the main thread: if Music hangs or waits
    /// for permission, the menu and the Stop button keep working.
    static let queue = DispatchQueue(label: "roombridge.music", qos: .userInitiated)

    /// Runs `work` in the background and delivers the result on the main thread.
    static func async<T>(_ work: @escaping () throws -> T,
                         then done: @escaping @MainActor (Result<T, Error>) -> Void) {
        queue.async {
            let result = Result { try work() }
            Task { @MainActor in done(result) }
        }
    }

    @discardableResult
    static func run(_ source: String, timeout: Int = 8) throws -> NSAppleEventDescriptor {
        var errorInfo: NSDictionary?
        let source = "with timeout of \(timeout) seconds\n\(source)\nend timeout"
        guard let script = NSAppleScript(source: source) else { throw BridgeError("Invalid script.") }
        let result = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            if errorInfo[NSAppleScript.errorNumber] as? Int == -1743 {   // errAEEventNotPermitted
                throw BridgeError(String(localized: "RoomBridge is not allowed to control Music yet."), pane: .automation)
            }
            let msg = errorInfo[NSAppleScript.errorMessage] as? String ?? "?"
            throw BridgeError(String(localized: "Music reported: \(msg)"))
        }
        return result
    }

    static func quoted(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    static func speakers() throws -> [Speaker] {
        let r = try run("""
        tell application "Music"
            set out to {}
            repeat with d in (every AirPlay device)
                set end of out to ((name of d) & tab & (persistent ID of d) & tab & (selected of d as text) & tab & (sound volume of d as text) & tab & (kind of d as text))
            end repeat
            return out
        end tell
        """)
        guard r.numberOfItems > 0 else { return [] }
        return (1...r.numberOfItems).compactMap { i in
            guard let line = r.atIndex(i)?.stringValue else { return nil }
            let p = line.components(separatedBy: "\t")
            guard p.count >= 5 else { return nil }
            return Speaker(id: p[1], name: p[0], kind: p[4], selected: p[2] == "true",
                                  volume: Double(p[3]) ?? 50)
        }
    }

    static func select(_ ids: [String]) throws {
        guard !ids.isEmpty else { return }
        let list = ids.map(quoted).joined(separator: ", ")
        try run("""
        tell application "Music"
            set wanted to {\(list)}
            set chosen to {}
            repeat with d in (every AirPlay device)
                if wanted contains (persistent ID of d) then set end of chosen to contents of d
            end repeat
            set current AirPlay devices to chosen
        end tell
        """)
    }

    /// Changes the selection without changing how loud the speakers are. Music redistributes
    /// the volumes when the group changes, sometimes only after a speaker has connected.
    /// `shown` holds the volumes in the interface, used for speakers that are being added.
    static func selectKeepingVolumes(_ ids: [String], shown: [String: Double]) throws {
        var wanted = shown.filter { ids.contains($0.key) }
        for sp in try speakers() where sp.selected && ids.contains(sp.id) { wanted[sp.id] = sp.volume }
        try select(ids)
        try holdVolumes(wanted, read: speakers, write: setVolume, pause: { Thread.sleep(forTimeInterval: 0.25) })
    }

    /// Puts back every volume that drifts, until all have been steady for a while.
    static func holdVolumes(_ wanted: [String: Double], read: () throws -> [Speaker],
                            write: (String, Int) throws -> Void, pause: () -> Void) throws {
        let steadyRounds = 6, maxRounds = 16
        var steady = 0
        for _ in 0..<maxRounds {
            let drifted = try read().filter { sp in
                sp.selected && wanted[sp.id].map { abs($0 - sp.volume) >= 1 } ?? false
            }
            steady = drifted.isEmpty ? steady + 1 : 0
            if steady >= steadyRounds { return }
            // Loudest first: raising one speaker can scale the others along.
            for sp in drifted.sorted(by: { wanted[$0.id]! > wanted[$1.id]! }) {
                try write(sp.id, Int(wanted[sp.id]!.rounded()))
            }
            pause()
        }
    }

    static func setVolume(_ id: String, _ volume: Int) throws {
        try run("""
        tell application "Music"
            repeat with d in (every AirPlay device)
                if (persistent ID of d) is \(quoted(id)) then set sound volume of d to \(volume)
            end repeat
        end tell
        """)
    }

    static func play(url: String) throws {
        // Generous timeout: the first time, macOS shows a permission dialog here.
        try run("tell application \"Music\" to open location \(quoted(url))", timeout: 60)
    }

    static func stop() {
        // Only when Music is running; otherwise AppleScript would launch it.
        guard isRunning else { return }
        _ = try? run("tell application \"Music\" to if player state is not stopped then stop", timeout: 3)
    }
}
