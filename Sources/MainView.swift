// The interface, shared by the window and the menu bar.

import SwiftUI

struct MainView: View {
    @ObservedObject var bridge: Bridge

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Picker("Sound from", selection: $bridge.sourceID) {
                if bridge.source == nil { Text("Choose an app").tag(bridge.sourceID) }
                ForEach(bridge.sources) { Text(verbatim: $0.name).tag($0.id) }
            }
            .disabled(bridge.running)
            if bridge.sources.isEmpty {
                hint("Open an app that plays sound; it then appears here.")
            }

            Button { bridge.running ? bridge.stop() : bridge.start() } label: {
                Text(bridge.running ? "Stop" : "Start").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!bridge.running && bridge.source == nil)
            if !bridge.hasConnected {
                hint("The first time, macOS asks permission to record system audio and to control Music. Both are needed. The sound stays on your own network.")
            }

            Divider()
            speakerList
            Divider()
            Toggle("Mute this app on the Mac itself", isOn: $bridge.muteOnMac)
                .disabled(bridge.running)
                .help("Prevents hearing the sound twice: from the Mac and from the speakers.")
            HStack {
                Button("About RoomBridge") { About.show() }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
        }
        .padding(16)
        .frame(width: 320)
        .onAppear {
            bridge.refreshSources()
            bridge.refreshSpeakersIfReady()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(verbatim: "RoomBridge").font(.headline)
                Spacer()
                Circle().fill(bridge.running ? Color.green : Color.secondary.opacity(0.4))
                    .frame(width: 9, height: 9)
                    .accessibilityHidden(true)
            }
            Text(bridge.status).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let pane = bridge.settingsPane {
                Button("Open System Settings") { NSWorkspace.shared.open(pane.url) }
            }
        }
    }

    @ViewBuilder private var speakerList: some View {
        HStack {
            Text("Speakers").font(.subheadline.bold())
            Spacer()
            Button { bridge.refreshSpeakers() } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.borderless)
                .help("Find speakers")
                .accessibilityLabel("Find speakers")
        }
        if bridge.speakers.isEmpty {
            hint("Your speakers appear here after you start.")
        }
        ForEach(bridge.speakers) { sp in
            VStack(alignment: .leading, spacing: 2) {
                Toggle(isOn: Binding(get: { sp.selected }, set: { _ in bridge.toggle(sp) })) {
                    Text(verbatim: bridge.label(for: sp))
                }
                .toggleStyle(.checkbox)
                HStack(spacing: 6) {
                    Image(systemName: "speaker.fill").font(.caption2).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Slider(value: Binding(get: { sp.volume }, set: { bridge.setVolume(sp, $0) }), in: 0...100)
                        .controlSize(.small)
                        .accessibilityLabel(Text("Volume of \(sp.name)"))
                    Text(verbatim: "\(Int(sp.volume))").font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary).frame(width: 26, alignment: .trailing)
                        .accessibilityHidden(true)
                }
                .padding(.leading, 20)
                .disabled(!sp.selected)
                .opacity(sp.selected ? 1 : 0.45)
            }
        }
    }

    private func hint(_ key: LocalizedStringKey) -> some View {
        Text(key).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

enum About {
    @MainActor static func show() {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let credits = NSAttributedString(
            string: String(localized: "about.credits"),
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor,
                         .paragraphStyle: style])
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
}
