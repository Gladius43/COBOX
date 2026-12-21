import Foundation
import IOBluetooth
import OSLog

/// IOBluetooth delivers channel callbacks on the run loop that opens the channel.
@MainActor
final class BoxLink: NSObject, @preconcurrency IOBluetoothRFCOMMChannelDelegate {
    private let logger = Logger(subsystem: "local.cobox.timebox", category: "RFCOMM")
    var report: ((String, Bool) -> Void)?
    var connecting: ((Bool) -> Void)?
    private var channel: IOBluetoothRFCOMMChannel?
    private var decoder = Timebox.Decoder()
    private var ready = false
    private var desired: [UInt8]?
    private var confirmed: [UInt8]?
    private var acknowledgedAt: TimeInterval?
    private var pending: [UInt8]?
    private var deadline: TimeInterval?
    private var retry = ConnectionRetry()
    private var wire: NSData?
    private var offset = 0

    private enum Discovery {
        case found(IOBluetoothDevice, BluetoothRFCOMMChannelID)
        case bluetoothOff, ambiguous, notPaired
    }
    private let discoveryQueue = DispatchQueue(label: "local.cobox.timebox.discovery", qos: .utility)
    private var discoveryInProgress = false
    private var discoveryGeneration = 0

    func show(_ command: [UInt8], force: Bool = false) {
        desired = command
        if force { confirmed = nil }
        pump()
    }

    func maintain(manual: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        if channel != nil {
            if ready, channel?.isOpen() != true {
                failed(T("Lost connection to TimeBox"))
            } else if let deadline, now >= deadline {
                failed(T("TimeBox is not responding"))
            } else {
                // Reconfirm an idle display so a silent link failure also triggers recovery.
                if ready, wire == nil, pending == nil, let acknowledgedAt, now - acknowledgedAt >= 60 {
                    confirmed = nil
                    pump()
                }
                return
            }
        }
        guard !discoveryInProgress, retry.canAttempt(at: now, manual: manual) else { return }
        discoveryInProgress = true
        logger.notice("TimeBox discovery started, manual=\(manual, privacy: .public)")
        let generation = discoveryGeneration
        connecting?(true)
        report?(T("Connecting to TimeBox…"), false)

        // Bluetooth's synchronous discovery and initial service setup can take
        // several seconds. Leave the main run loop available for audio routing,
        // the offline guide, timers and delivery of Bluetooth callbacks.
        discoveryQueue.async { [weak self] in
            let result = Self.discover()
            DispatchQueue.main.async { [weak self] in
                self?.completeDiscovery(result, generation: generation)
            }
        }
    }

    private nonisolated static func discover() -> Discovery {
        if IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateOFF {
            return .bluetoothOff
        }
        let boxes = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? [])
            .filter { $0.name?.lowercased() == "timebox-audio" }
        let connected = boxes.filter { $0.isConnected() }
        guard connected.count <= 1, boxes.count <= 1 || connected.count == 1 else {
            return .ambiguous
        }
        // Request the serial connection directly. The device may be paired but offline.
        guard let device = connected.first ?? boxes.first else { return .notPaired }
        var port: BluetoothRFCOMMChannelID = 4
        if let service = device.getServiceRecord(for: IOBluetoothSDPUUID(uuid16: 0x1101)) {
            var value: BluetoothRFCOMMChannelID = 0
            if service.getRFCOMMChannelID(&value) == kIOReturnSuccess, value > 0 { port = value }
        }
        return .found(device, port)
    }

    private func completeDiscovery(_ result: Discovery, generation: Int) {
        discoveryInProgress = false
        // A pause or sleep may have invalidated this attempt while it was running.
        guard generation == discoveryGeneration else { return }
        switch result {
        case .bluetoothOff: failed(T("Turn on Bluetooth on your Mac"))
        case .ambiguous: failed(T("Select one TimeBox in Bluetooth settings"))
        case .notPaired: failed(T("Connect TimeBox-audio to your Mac"))
        case let .found(device, port):
            var handle: IOBluetoothRFCOMMChannel?
            let status = device.openRFCOMMChannelAsync(&handle, withChannelID: port, delegate: self)
            guard status == kIOReturnSuccess, let handle else {
                failed(T("TimeBox channel unavailable"))
                return
            }
            channel = handle
            // Start the connection timeout only after the discovery has finished.
            deadline = ProcessInfo.processInfo.systemUptime + 15
            if handle.isOpen() { opened() }
        }
    }

    private func failed(_ message: String) {
        retry.failed(at: ProcessInfo.processInfo.systemUptime)
        disconnect(message)
    }

    func close(_ message: String = T("Paused")) {
        discoveryGeneration += 1
        retry.reset()
        disconnect(message)
    }

    private func disconnect(_ message: String) {
        let old = channel
        channel = nil
        ready = false
        deadline = nil
        old?.setDelegate(nil)
        old?.close()
        decoder = Timebox.Decoder()
        wire = nil
        pending = nil
        confirmed = nil
        acknowledgedAt = nil
        connecting?(false)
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
        connecting?(false)
        logger.notice("TimeBox RFCOMM open")
        report?(T("TimeBox connected"), true)
        pump()
    }

    private func pump() {
        guard ready, wire == nil, pending == nil, let desired, desired != confirmed else { return }
        wire = NSData(data: Data(Timebox.packet(desired)))
        offset = 0
        pending = desired
        deadline = ProcessInfo.processInfo.systemUptime + 5
        writeChunk()
    }

    private func writeChunk() {
        guard let wire, let channel else { return }
        let length = min(Int(channel.getMTU()), wire.length - offset)
        guard length > 0 else { failed(T("TimeBox channel error")); return }
        let start = UnsafeMutableRawPointer(mutating: wire.bytes.advanced(by: offset))
        offset += length
        guard channel.writeAsync(start, length: UInt16(length), refcon: nil) == kIOReturnSuccess else {
            failed(T("Could not send the frame")); return
        }
    }

    func rfcommChannelOpenComplete(_ channel: IOBluetoothRFCOMMChannel!, status: IOReturn) {
        guard channel === self.channel else { return }
        if status == kIOReturnSuccess { opened() } else { failed(T("TimeBox unavailable")) }
    }
    func rfcommChannelClosed(_ channel: IOBluetoothRFCOMMChannel!) {
        if channel === self.channel { failed(T("Lost connection to TimeBox")) }
    }
    func rfcommChannelWriteComplete(_ channel: IOBluetoothRFCOMMChannel!,
                                    refcon: UnsafeMutableRawPointer!, status: IOReturn) {
        guard channel === self.channel, let wire else { return }
        guard status == kIOReturnSuccess else { failed(T("Bluetooth write failed")); return }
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
            guard message[2] == 0x55 else { failed(T("TimeBox rejected the command")); return }
            retry.reset()
            acknowledgedAt = ProcessInfo.processInfo.systemUptime
            confirmed = pending
            self.pending = nil
            if wire == nil { deadline = nil }
            logger.notice("TimeBox ACK command=\(message[1], privacy: .public)")
            report?(T("TimeBox confirmed the display update"), true)
            pump()
        }
    }
}
