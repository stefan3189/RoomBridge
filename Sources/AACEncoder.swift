// PCM -> AAC (ADTS), using the encoder that ships with macOS.

import AVFoundation

final class AACEncoder {
    private let converter: AVAudioConverter
    private let aacFormat: AVAudioFormat
    private let srIndex: Int
    private let channels: Int
    private var pending: [AVAudioPCMBuffer] = []
    private let queue = DispatchQueue(label: "roombridge.encoder")
    private let output: (Data) -> Void

    init(input: AVAudioFormat, output: @escaping (Data) -> Void) throws {
        let rates: [Double] = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000]
        guard let idx = rates.firstIndex(of: input.sampleRate) else {
            throw BridgeError(String(localized: "Sample rate \(Int(input.sampleRate)) Hz is not supported."))
        }
        srIndex = idx
        channels = Int(min(input.channelCount, 2))
        var desc = AudioStreamBasicDescription(
            mSampleRate: input.sampleRate, mFormatID: kAudioFormatMPEG4AAC,
            mFormatFlags: UInt32(MPEG4ObjectID.AAC_LC.rawValue), mBytesPerPacket: 0,
            mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: UInt32(channels),
            mBitsPerChannel: 0, mReserved: 0)
        guard let fmt = AVAudioFormat(streamDescription: &desc),
              let conv = AVAudioConverter(from: input, to: fmt) else {
            throw BridgeError(String(localized: "The audio encoder could not be created."))
        }
        conv.bitRate = 256_000
        aacFormat = fmt
        converter = conv
        self.output = output
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        queue.async {
            self.pending.append(buffer)
            self.drain()
        }
    }

    private func drain() {
        let out = AVAudioCompressedBuffer(format: aacFormat, packetCapacity: 16,
                                          maximumPacketSize: max(converter.maximumOutputPacketSize, 1536))
        while true {
            var error: NSError?
            let status = converter.convert(to: out, error: &error) { _, inputStatus in
                if self.pending.isEmpty {
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                inputStatus.pointee = .haveData
                return self.pending.removeFirst()
            }
            emit(out)
            if status != .haveData { break }
        }
    }

    private func emit(_ buf: AVAudioCompressedBuffer) {
        guard buf.packetCount > 0, let descs = buf.packetDescriptions else { return }
        var data = Data()
        let base = buf.data.assumingMemoryBound(to: UInt8.self)
        for i in 0..<Int(buf.packetCount) {
            let d = descs[i]
            let len = Int(d.mDataByteSize)
            data.append(contentsOf: adtsHeader(payload: len))
            data.append(base + Int(d.mStartOffset), count: len)
        }
        output(data)
    }

    private func adtsHeader(payload: Int) -> [UInt8] {
        let full = payload + 7
        return [
            0xFF, 0xF1,
            UInt8((1 << 6) | (srIndex << 2) | (channels >> 2)),
            UInt8(((channels & 3) << 6) | (full >> 11)),
            UInt8((full >> 3) & 0xFF),
            UInt8(((full & 7) << 5) | 0x1F),
            0xFC,
        ]
    }
}
