import AudioToolbox
import Foundation

enum Chime {
    static let rate = 44100
    /// Mono PCM, with a short lead-in so an idle Bluetooth link can wake.
    static func samples(_ event: Signal, volume: Int) -> [Int16] {
        let notes: [Double]
        switch event {
        case .question: notes = [523,698]
        case .reply: notes = [784]
        case .failed: notes = [440,330]
        case .review: notes = [587,440]
        case .success: notes = [659,784]
        case .reset: notes = [523,659,784]
        case .timer: notes = [392,523]
        }
        let level = Double(min(100, max(0, volume))) * 85
        var pcm = [Int16](repeating: 0, count: Int(Double(rate) * 1.35))
        for (index, frequency) in notes.enumerated() {
            let start = Int((0.22 + Double(index) * 0.18) * Double(rate))
            for i in 0..<(rate / 2) {
                let t = Double(i) / Double(rate)
                let envelope = min(1,t * 90) * exp(-10*t) * min(1,(0.5-t)*40)
                let phase = 2 * Double.pi * t * frequency
                let value = envelope * (sin(phase) + 0.12 * sin(phase*2.003))
                pcm[start+i] += Int16(value * level)
            }
        }
        return pcm
    }
}

/// Each cue has its own explicitly bound output. Never change either system default.
@MainActor
final class ChimePlayer {
    private var queue: AudioQueueRef?
    private var cleanup: Task<Void,Never>?

    func stop() {
        cleanup?.cancel()
        cleanup = nil
        if let queue { AudioQueueDispose(queue, true) }
        queue = nil
    }

    @discardableResult
    func play(_ signal: Signal, volume: Int, device: AudioRouteDevice?) -> Bool {
        stop()
        guard let device, device.isTimeBox, device.isEligible(for: .output) else { return false }
        let pcm = Chime.samples(signal, volume: volume)
        var format = AudioStreamBasicDescription(mSampleRate: Double(Chime.rate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
        var output: AudioQueueRef?
        guard AudioQueueNewOutput(&format, { _,_,_ in }, nil, nil, nil, 0, &output) == noErr,
              let output else { return false }
        queue = output
        var uid = device.uid as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        var actual: Unmanaged<CFString>?
        var buffer: AudioQueueBufferRef?
        let length = UInt32(pcm.count * MemoryLayout<Int16>.size)
        let bound = withUnsafePointer(to: &uid) {
            AudioQueueSetProperty(output, kAudioQueueProperty_CurrentDevice, $0, size)
        }
        guard bound == noErr,
              AudioQueueGetProperty(output, kAudioQueueProperty_CurrentDevice, &actual, &size) == noErr,
              let actual, actual.takeRetainedValue() as String == device.uid,
              AudioQueueAllocateBuffer(output, length, &buffer) == noErr, let buffer else {
            stop()
            return false
        }
        pcm.withUnsafeBytes { buffer.pointee.mAudioData.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        buffer.pointee.mAudioDataByteSize = length
        guard AudioQueueEnqueueBuffer(output, buffer, 0, nil) == noErr,
              AudioQueueStart(output, nil) == noErr else {
            stop()
            return false
        }
        cleanup = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if !Task.isCancelled { self?.stop() }
        }
        return true
    }
}
