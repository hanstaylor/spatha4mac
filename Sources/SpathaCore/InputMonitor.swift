import Foundation
import IOKit.hid

/// One input event from the Spatha X, normalised to a stable identity string.
public struct InputEvent: Sendable, Equatable {
    public enum Kind: String, Sendable { case button, key, consumer, wheel, pan, vendor, other }
    public let kind: Kind
    public let code: Int        // HID usage (or report id for vendor)
    public let value: Int       // 1/0 for press/release, delta for wheel
    public let raw: String      // hex of raw report for vendor events
    public let time: Date

    /// Identity of the *source* (ignores press/release), e.g. "button 4", "key 0x46", "wheel +".
    public var id: String {
        switch kind {
        case .button: return "button \(code)"
        case .key: return String(format: "key 0x%02x", code)
        case .consumer: return String(format: "consumer 0x%03x", code)
        case .wheel: return value > 0 ? "wheel +" : "wheel -"
        case .pan: return value > 0 ? "pan +" : "pan -"
        case .vendor: return "vendor " + raw
        case .other: return String(format: "usage 0x%x", code)
        }
    }

    /// True for the "down" edge (or any wheel tick / vendor report).
    public var isPress: Bool {
        switch kind {
        case .wheel, .pan, .vendor: return true
        default: return value != 0
        }
    }

    public var label: String {
        switch kind {
        case .button:
            let names = [1: "left click", 2: "right click", 3: "middle click", 4: "back", 5: "forward"]
            return names[code].map { "\($0) (button \(code))" } ?? "mouse button \(code)"
        case .key: return "key \(HIDKeys.name(code)) (0x\(String(code, radix: 16)))"
        default: return id
        }
    }
}

public enum HIDKeys {
    public static func name(_ c: Int) -> String {
        switch c {
        case 0x04...0x1D: return String(UnicodeScalar(UInt8(65 + c - 4)))
        case 0x1E...0x26: return "\(c - 0x1D)"
        case 0x27: return "0"
        case 0x3A...0x45: return "F\(c - 0x39)"
        case 0x68...0x73: return "F\(c - 0x68 + 13)"
        default:
            let n: [Int: String] = [0x28: "Enter", 0x29: "Esc", 0x2A: "Backspace", 0x2B: "Tab", 0x2C: "Space",
                                    0x46: "PrintScreen", 0x47: "ScrollLock", 0x48: "Pause", 0x49: "Insert",
                                    0x4A: "Home", 0x4B: "PageUp", 0x4C: "Delete", 0x4D: "End", 0x4E: "PageDown",
                                    0x4F: "Right", 0x50: "Left", 0x51: "Down", 0x52: "Up", 0x65: "Menu"]
            return n[c] ?? String(format: "0x%02x", c)
        }
    }
}

public struct InterfaceStatus: Sendable {
    public let usagePage: Int
    public let usage: Int
    public let openResult: Int32
    public var ok: Bool { openResult == 0 }
    public var name: String {
        switch (usagePage, usage) {
        case (0x01, 0x02): return "mouse"
        case (0x01, 0x06): return "keyboard"
        case (0x0C, _): return "consumer/keyboard"
        case (0xFF01, _): return "vendor (config)"
        default: return String(format: "0x%x/0x%x", usagePage, usage)
        }
    }
    public var resultText: String {
        switch UInt32(bitPattern: openResult) {
        case 0: return "listening"
        case 0xE00002C5: return "held exclusively by another app (Karabiner?)"
        case 0xE00002E2: return "not permitted (Input Monitoring)"
        default: return String(format: "error 0x%08x", UInt32(bitPattern: openResult))
        }
    }
}

/// Passive (non-exclusive) listener on every HID interface of the Spatha X. Never seizes the device.
public final class InputMonitor {
    public static let vendorID = 0x0B05
    public static let productIDs = [0x1979, 0x1977]

    public var onEvent: ((InputEvent) -> Void)?
    public private(set) var interfaces: [InterfaceStatus] = []

    private let manager: IOHIDManager
    private var reportBuffers: [UnsafeMutablePointer<UInt8>] = []
    private var opened: [IOHIDDevice] = []

    public init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matches = Self.productIDs.map { [kIOHIDVendorIDKey: Self.vendorID, kIOHIDProductIDKey: $0] as [String: Any] }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
    }

    deinit {
        for d in opened {
            IOHIDDeviceUnscheduleFromRunLoop(d, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDDeviceClose(d, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        reportBuffers.forEach { $0.deallocate() }
    }

    /// Opens all interfaces on the current run loop. Returns per-interface status.
    @discardableResult
    public func start() -> [InterfaceStatus] {
        let ctx = Unmanaged.passUnretained(self).toOpaque()

        var out: [InterfaceStatus] = []
        let devs = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
        for d in devs {
            let up = (IOHIDDeviceGetProperty(d, kIOHIDPrimaryUsagePageKey as CFString) as? Int) ?? -1
            let u = (IOHIDDeviceGetProperty(d, kIOHIDPrimaryUsageKey as CFString) as? Int) ?? -1
            let r = IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeNone))
            out.append(InterfaceStatus(usagePage: up, usage: u, openResult: r))
            guard r == 0 else { continue }
            // per-device callbacks: manager-level callbacks only cover devices opened via IOHIDManagerOpen
            IOHIDDeviceRegisterInputValueCallback(d, { ctx, _, _, value in
                guard let ctx else { return }
                Unmanaged<InputMonitor>.fromOpaque(ctx).takeUnretainedValue().handle(value: value)
            }, ctx)
            IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetCurrent(), CFRunLoopMode.commonModes.rawValue)
            opened.append(d)
            if r == 0 && up == 0xFF01 {
                // vendor interface: watch raw reports in case the mouse announces button presses there
                let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
                reportBuffers.append(buf)
                IOHIDDeviceRegisterInputReportCallback(d, buf, 64, { ctx, _, _, _, reportID, report, len in
                    guard let ctx else { return }
                    let bytes = UnsafeBufferPointer(start: report, count: min(len, 16))
                    let hex = bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
                    let ev = InputEvent(kind: .vendor, code: Int(reportID), value: 1, raw: hex, time: Date())
                    Unmanaged<InputMonitor>.fromOpaque(ctx).takeUnretainedValue().onEvent?(ev)
                }, ctx)
            }
        }
        interfaces = out.sorted { $0.name < $1.name }
        return interfaces
    }

    private func handle(value: IOHIDValue) {
        let el = IOHIDValueGetElement(value)
        let page = Int(IOHIDElementGetUsagePage(el))
        let usage = Int(IOHIDElementGetUsage(el))
        let v = IOHIDValueGetIntegerValue(value)
        let kind: InputEvent.Kind
        switch (page, usage) {
        case (0x01, 0x30), (0x01, 0x31): return               // pointer motion
        case (0x01, 0x38): if v == 0 { return }; kind = .wheel
        case (0x0C, 0x238): if v == 0 { return }; kind = .pan
        case (0x09, _): kind = .button
        case (0x07, 0x04...0xE7): kind = .key
        case (0x07, _): return                                 // rollover/padding
        case (0x0C, _): if usage == 0 { return }; kind = .consumer
        case (0xFF00...0xFFFF, _): return                      // vendor elements handled as raw reports
        default: if usage == 0 || usage == 0xFFFFFFFF { return }; kind = .other
        }
        onEvent?(InputEvent(kind: kind, code: usage, value: v, raw: "", time: Date()))
    }
}

/// Watches for the Spatha (dongle or cable) appearing or disappearing, e.g. replugging the dongle
/// or the mouse waking. Fires `onChange` (debounced) so the caller can reconnect.
public final class DeviceWatcher {
    public var onChange: (() -> Void)?
    private let manager: IOHIDManager
    private let started = Date()
    private var pending: DispatchWorkItem?

    public init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matches = InputMonitor.productIDs.map {
            [kIOHIDVendorIDKey: InputMonitor.vendorID, kIOHIDProductIDKey: $0] as [String: Any]
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let cb: IOHIDDeviceCallback = { ctx, _, _, _ in
            guard let ctx else { return }
            Unmanaged<DeviceWatcher>.fromOpaque(ctx).takeUnretainedValue().changed()
        }
        IOHIDManagerRegisterDeviceMatchingCallback(manager, cb, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, cb, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    deinit {
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    private func changed() {
        // the initial enumeration reports every existing interface; ignore it
        guard Date().timeIntervalSince(started) > 1.5 else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.onChange?() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }
}

/// Whether Karabiner-Elements' core service is running (it seizes the Spatha's keyboard interface).
public func karabinerIsRunning() -> Bool {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
    p.arguments = ["-f", "Karabiner-Core-Service"]
    p.standardOutput = FileHandle.nullDevice
    try? p.run()
    p.waitUntilExit()
    return p.terminationStatus == 0
}
