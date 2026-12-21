// RoomBridge plays the sound of one Mac app on several AirPlay speakers at once.
// It captures the sound, offers it as a stream on this Mac and lets Music play that
// stream, because Music can send to more than one speaker.

import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var signalSources: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Shut down cleanly on `kill`, so no app stays muted.
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler { NSApp.terminate(nil) }
            src.resume()
            signalSources.append(src)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { Bridge.shared.shutdown() }
    }

    /// Clicking the Dock icon brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { NSApp.windows.first { $0.identifier?.rawValue == "main" }?.makeKeyAndOrderFront(nil) }
        return true
    }
}

@main
struct RoomBridgeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ObservedObject private var bridge = Bridge.shared

    var body: some Scene {
        Window("RoomBridge", id: "main") {
            MainView(bridge: bridge)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About RoomBridge") { About.show() }
            }
        }

        MenuBarExtra {
            MainView(bridge: bridge)
        } label: {
            Image(systemName: bridge.running ? "hifispeaker.2.fill" : "hifispeaker.2")
                .accessibilityLabel(Text(verbatim: "RoomBridge"))
        }
        .menuBarExtraStyle(.window)
    }
}
