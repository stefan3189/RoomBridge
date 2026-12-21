// Captures the live audio of one app with a Core Audio process tap.
// Nothing is written to disk.

import AppKit
import AVFoundation
import CoreAudio

/// An app whose sound can be sent to the speakers.
struct SourceApp: Identifiable, Hashable {
    let id: String      // bundle identifier
    let name: String

    /// Music plays the stream itself (feedback loop). Safari plays its sound through a
    /// shared system process, so a tap on Safari would only ever deliver silence.
    private static let excluded: Set<String> = [
        "com.apple.Music", "com.apple.Safari", Bundle.main.bundleIdentifier ?? "",
    ]

    /// Regular apps that currently have an audio connection.
    static func available() -> [SourceApp] {
        let audioIDs = AudioCapture.allProcesses().map(\.bundleID)
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications.compactMap { app -> SourceApp? in
            guard app.activationPolicy == .regular, let id = app.bundleIdentifier,
                  !excluded.contains(id),
                  audioIDs.contains(where: { AudioCapture.belongs($0, to: id) }),
                  seen.insert(id).inserted else { return nil }
            return SourceApp(id: id, name: app.localizedName ?? id)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

final class AudioCapture {
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "roombridge.capture", qos: .userInteractive)
    /// The processes being captured now (empty = no capture active).
    private(set) var capturedProcesses: Set<AudioObjectID> = []
    /// The output device the capture is clocked to.
    private(set) var outputUID: String?

    static func allProcesses() -> [(object: AudioObjectID, bundleID: String)] {
        caGetIDs(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList)
            .map { ($0, caGetString($0, kAudioProcessPropertyBundleID) ?? "") }
    }

    /// True for the app itself and its helpers (`com.example.app.helper`).
    static func belongs(_ processID: String, to bundleID: String) -> Bool {
        processID == bundleID || processID.hasPrefix(bundleID + ".")
    }

    static func processes(of bundleID: String) -> [AudioObjectID] {
        allProcesses().filter { belongs($0.bundleID, to: bundleID) }.map(\.object)
    }

    static func currentOutputUID() -> String? {
        caGet(AudioObjectID(kAudioObjectSystemObject),
              kAudioHardwarePropertyDefaultSystemOutputDevice, AudioObjectID(0))
            .flatMap { caGetString($0, kAudioDevicePropertyDeviceUID) }
    }

    /// True while at least one captured process is playing.
    var sourceIsPlaying: Bool {
        capturedProcesses.contains { caGet($0, kAudioProcessPropertyIsRunningOutput, UInt32(0)) == 1 }
    }

    func start(source: SourceApp, muteOnMac: Bool,
               onBuffer: @escaping (AVAudioPCMBuffer) -> Void) throws -> AVAudioFormat {
        stop()
        do {
            return try open(source: source, muteOnMac: muteOnMac, onBuffer: onBuffer)
        } catch {
            stop()
            throw error
        }
    }

    private func open(source: SourceApp, muteOnMac: Bool,
                      onBuffer: @escaping (AVAudioPCMBuffer) -> Void) throws -> AVAudioFormat {
        let processes = Self.processes(of: source.id)
        guard !processes.isEmpty else {
            throw BridgeError(String(localized: "No sound found from \(source.name). Open it, play something and try again."))
        }

        let desc = CATapDescription(stereoMixdownOfProcesses: processes)
        desc.uuid = UUID()
        desc.name = "RoomBridge"
        desc.isPrivate = true
        desc.muteBehavior = muteOnMac ? .mutedWhenTapped : .unmuted

        try check(AudioHardwareCreateProcessTap(desc, &tapID))

        guard var asbd = caGet(tapID, kAudioTapPropertyFormat, AudioStreamBasicDescription()),
              let fmt = AVAudioFormat(streamDescription: &asbd) else {
            throw BridgeError(String(localized: "The audio format is not supported."))
        }
        guard let outUID = Self.currentOutputUID() else {
            throw BridgeError(String(localized: "No sound output found on this Mac."))
        }

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "RoomBridge",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: desc.uuid.uuidString,
            ]],
        ]
        try check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID))

        try check(AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) { _, input, _, _, _ in
            guard let tmp = AVAudioPCMBuffer(pcmFormat: fmt, bufferListNoCopy: input, deallocator: nil),
                  tmp.frameLength > 0,
                  let copy = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: tmp.frameLength) else { return }
            copy.frameLength = tmp.frameLength
            let src = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            let dst = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
            for i in 0..<min(src.count, dst.count) {
                guard let s = src[i].mData, let d = dst[i].mData else { continue }
                memcpy(d, s, Int(min(src[i].mDataByteSize, dst[i].mDataByteSize)))
            }
            onBuffer(copy)
        })
        try check(AudioDeviceStart(aggregateID, procID))
        capturedProcesses = Set(processes)
        outputUID = outUID
        return fmt
    }

    private func check(_ err: OSStatus) throws {
        guard err == noErr else {
            throw BridgeError(String(localized: "The sound could not be captured (error \(Int(err)))."),
                              pane: .audioCapture)
        }
    }

    func stop() {
        if aggregateID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(aggregateID, procID)
                AudioDeviceDestroyIOProcID(aggregateID, procID)
            }
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        procID = nil
        capturedProcesses = []
        outputUID = nil
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
    }
}
