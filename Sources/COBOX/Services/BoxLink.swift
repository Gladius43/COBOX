import Foundation
import IOBluetooth
import OSLog

/// IOBluetooth delivers channel callbacks on the run loop that opens the channel.
@MainActor
final class BoxLink: NSObject, @preconcurrency IOBluetoothRFCOMMChannelDelegate {
    private let logger = Logger(subsystem: "local.cobox.timebox", category: "RFCOMM")
    var report: ((String, Bool) -> Void)?
    private var channel: IOBluetoothRFCOMMChannel?
    private var decoder = Timebox.Decoder()
    private var ready = false
    private var desired: [UInt8]?
    private var confirmed: [UInt8]?
    private var pending: [UInt8]?
    private var deadline: Date?
    private var retryAfter = Date.distantPast
    private var wire: NSData?
    private var offset = 0

    func show(_ command: [UInt8], force: Bool = false) {
        desired = command
        if force { confirmed = nil }
        pump()
    }

    func maintain(manual: Bool = false) {
        if let deadline, deadline < Date() { close(T("TimeBox is not responding")) }
        guard channel == nil, manual || Date() >= retryAfter else { return }
        retryAfter = Date().addingTimeInterval(20)
        let boxes = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? [])
            .filter { $0.name?.lowercased() == "timebox-audio" }
        let connected = boxes.filter { $0.isConnected() }
        guard connected.count <= 1, boxes.count <= 1 || connected.count == 1 else {
            report?(T("Select one TimeBox in Bluetooth settings"), false); return
        }
        // Do not take audio away from another host in the background.
        guard let device = connected.first ?? (manual ? boxes.first : nil) else {
            report?(T("Connect TimeBox-audio to your Mac"), false); return
        }
        var port: BluetoothRFCOMMChannelID = 4
        if let service = device.getServiceRecord(for: IOBluetoothSDPUUID(uuid16: 0x1101)) {
            var value: BluetoothRFCOMMChannelID = 0
            if service.getRFCOMMChannelID(&value) == kIOReturnSuccess, value > 0 { port = value }
        }
        report?(T("Connecting to TimeBox…"), false)
        var handle: IOBluetoothRFCOMMChannel?
        deadline = Date().addingTimeInterval(10)
        let status = device.openRFCOMMChannelAsync(&handle, withChannelID: port, delegate: self)
        guard status == kIOReturnSuccess, let handle else { close(T("TimeBox channel unavailable")); return }
        channel = handle
        if handle.isOpen() { opened() }
    }

    func close(_ message: String = T("Paused")) {
        let old = channel
        channel = nil
        ready = false
        deadline = nil
        retryAfter = Date().addingTimeInterval(12)
        old?.setDelegate(nil)
        old?.close()
        decoder = Timebox.Decoder()
        wire = nil
        pending = nil
        confirmed = nil
        report?(message, false)
    }

    func restoreClock() {
        // On sleep/quit make a best effort to avoid leaving a stale reading.
        if let channel, ready, wire == nil {
            var bytes = Timebox.packet(Timebox.clock)
            let length = UInt16(bytes.count)
            _ = channel.writeSync(&bytes, length: length)
        }
        close()
    }

    private func opened() {
        guard !ready else { return }
        ready = true
        deadline = nil
        logger.notice("TimeBox RFCOMM open")
        report?(T("TimeBox connected"), true)
        pump()
    }

    private func pump() {
        guard ready, wire == nil, pending == nil, let desired, desired != confirmed else { return }
        wire = NSData(data: Data(Timebox.packet(desired)))
        offset = 0
        pending = desired
        deadline = Date().addingTimeInterval(5)
        writeChunk()
    }

    private func writeChunk() {
        guard let wire, let channel else { return }
        let length = min(Int(channel.getMTU()), wire.length - offset)
        guard length > 0 else { close(T("TimeBox channel error")); return }
        let start = UnsafeMutableRawPointer(mutating: wire.bytes.advanced(by: offset))
        offset += length
        guard channel.writeAsync(start, length: UInt16(length), refcon: nil) == kIOReturnSuccess else {
            close(T("Could not send the frame")); return
        }
    }

    func rfcommChannelOpenComplete(_ channel: IOBluetoothRFCOMMChannel!, status: IOReturn) {
        guard channel === self.channel else { return }
        if status == kIOReturnSuccess { opened() } else { close(T("TimeBox unavailable")) }
    }
    func rfcommChannelClosed(_ channel: IOBluetoothRFCOMMChannel!) {
        if channel === self.channel { close(T("Lost connection to TimeBox")) }
    }
    func rfcommChannelWriteComplete(_ channel: IOBluetoothRFCOMMChannel!,
                                    refcon: UnsafeMutableRawPointer!, status: IOReturn) {
        guard channel === self.channel, let wire else { return }
        guard status == kIOReturnSuccess else { close(T("Bluetooth write failed")); return }
        if offset < wire.length { writeChunk(); return }
        self.wire = nil
        if pending == nil { deadline = nil; pump() }
    }
    func rfcommChannelData(_ channel: IOBluetoothRFCOMMChannel!,
                           data pointer: UnsafeMutableRawPointer!, length: Int) {
        guard channel === self.channel, let pointer, length > 0 else { return }
        let data = Array(UnsafeRawBufferPointer(start: pointer, count: length))
        for message in decoder.feed(data) {
            guard message.count >= 3, message[0] == 4, let pending, message[1] == pending.first else { continue }
            guard message[2] == 0x55 else { close(T("TimeBox rejected the command")); return }
            confirmed = pending
            self.pending = nil
            if wire == nil { deadline = nil }
            logger.notice("TimeBox ACK command=\(message[1], privacy: .public)")
            report?(T("TimeBox confirmed the display update"), true)
            pump()
        }
    }
}
