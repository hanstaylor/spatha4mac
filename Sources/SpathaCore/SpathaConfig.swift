import Foundation
import IOKit.hid

public enum SpathaConfigError: LocalizedError {
    case notFound, asleep, noResponse(UInt16), writeFailed(Int32), verifyFailed(String)

    public var errorDescription: String? {
        switch self {
        case .notFound: return "Spatha X not found."
        case .asleep: return "The mouse rejected that (or is asleep). Move it and try again."
        case .noResponse(let c): return String(format: "No response from the mouse (command 0x%04x).", c)
        case .writeFailed(let r): return String(format: "Couldn't send to the mouse (0x%08x).", UInt32(bitPattern: r))
        case .verifyFailed(let b): return "The mouse didn't take the new binding for: \(b)."
        }
    }
}

public struct DeviceSettings: Equatable, Sendable {
    public var dpi: [Int]            // 4 stages, cycled by the DPI button
    public var pollingHz: Int
    public var debounceMs: Int
    public var angleSnapping: Bool
    public init(dpi: [Int], pollingHz: Int, debounceMs: Int, angleSnapping: Bool) {
        self.dpi = dpi; self.pollingHz = pollingHz; self.debounceMs = debounceMs; self.angleSnapping = angleSnapping
    }
}

public struct LEDState: Equatable, Sendable {
    public var mode: Int             // see LEDMode
    public var brightness: Int       // 0-100
    public var r: Int, g: Int, b: Int
    public var direction: Int        // rainbow wave direction (0/1)
    public var speed: Int            // animation speed (Armoury Crate default 7)
    public init(mode: Int, brightness: Int, r: Int, g: Int, b: Int, direction: Int = 1, speed: Int = 7) {
        self.mode = mode; self.brightness = brightness; self.r = r; self.g = g; self.b = b
        self.direction = direction; self.speed = speed
    }
}

/// Light zones (verified on the user's mouse). Writing `.all` sets the three physical zones at once;
/// rainbow wave is only accepted on `.all`.
public enum LEDZone: Int, CaseIterable, Identifiable, Sendable {
    case logo = 0, wheel = 1, side = 2, all = 3
    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .logo: return "Logo"
        case .wheel: return "Scroll wheel"
        case .side: return "Thumb buttons"
        case .all: return "All lights"
        }
    }
    public static let physical: [LEDZone] = [.logo, .wheel, .side]
}

public enum LEDMode: Int, CaseIterable, Identifiable, Sendable {
    case staticColor = 0, breathing = 1, colorCycle = 2, rainbow = 3, reactive = 4, battery = 6
    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .staticColor: return "Static"
        case .breathing: return "Breathing"
        case .colorCycle: return "Color cycle"
        case .rainbow: return "Rainbow"
        case .reactive: return "Reactive"
        case .battery: return "Battery"
        }
    }
    public var symbol: String {
        switch self {
        case .staticColor: return "circle.fill"
        case .breathing: return "wind"
        case .colorCycle: return "arrow.triangle.2.circlepath"
        case .rainbow: return "rainbow"
        case .reactive: return "hand.tap"
        case .battery: return "battery.75percent"
        }
    }
    public var usesColor: Bool { self == .staticColor || self == .breathing || self == .reactive }
    /// Rainbow wave spans the whole mouse, so the firmware only takes it for all zones at once.
    public var allZonesOnly: Bool { self == .rainbow }
}

/// Talks to the Spatha X's vendor config interface (usage page 0xFF01) with 64-byte reports.
/// All IOKit work happens on one private thread; the public methods block, so call them off the main thread.
public final class SpathaConfig: @unchecked Sendable {
    public static let pollingRates = [125, 250, 500, 1000]
    public static let debounceTimes = [4, 8, 12, 16, 20, 24, 28, 32]
    public static let dpiRange = 100...19000
    public static let dpiStep = 50

    static let hidMode = CFRunLoopMode("org.nofriction.spatha4mac.config" as CFString)

    private var runLoop: CFRunLoop!
    private var manager: IOHIDManager?
    private var device: IOHIDDevice?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var response: [UInt8]?

    public init() {
        let ready = DispatchSemaphore(value: 0)
        let t = Thread { [unowned self] in
            self.runLoop = CFRunLoopGetCurrent()
            // keep the run loop alive with a dormant timer
            let keepAlive = CFRunLoopTimerCreateWithHandler(kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + 1e9, 1e9, 0, 0) { _ in }
            CFRunLoopAddTimer(self.runLoop, keepAlive, .defaultMode)
            ready.signal()
            CFRunLoopRun()
        }
        t.name = "SpathaConfig"
        t.start()
        ready.wait()
    }

    /// Runs `body` on the config thread and waits for it.
    private func onThread<T>(_ body: @escaping () throws -> T) throws -> T {
        var result: Result<T, Error>!
        let done = DispatchSemaphore(value: 0)
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue) {
            result = Result { try body() }
            done.signal()
        }
        CFRunLoopWakeUp(runLoop)
        done.wait()
        return try result.get()
    }

    private func openDevice() throws -> IOHIDDevice {
        if let device { return device }
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matches = InputMonitor.productIDs.map {
            [kIOHIDVendorIDKey: InputMonitor.vendorID, kIOHIDProductIDKey: $0,
             kIOHIDPrimaryUsagePageKey: 0xFF01] as [String: Any]
        }
        IOHIDManagerSetDeviceMatchingMultiple(m, matches as CFArray)
        guard let d = (IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>)?.first else { throw SpathaConfigError.notFound }
        let r = IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeNone))
        guard r == kIOReturnSuccess else { throw SpathaConfigError.writeFailed(r) }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(d, buffer, 64, { ctx, _, _, _, _, report, len in
            guard let ctx else { return }
            let me = Unmanaged<SpathaConfig>.fromOpaque(ctx).takeUnretainedValue()
            me.response = Array(UnsafeBufferPointer(start: report, count: len))
        }, ctx)
        IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetCurrent(), Self.hidMode.rawValue)
        manager = m
        device = d
        return d
    }

    private func dropDevice() {
        if let d = device {
            IOHIDDeviceUnscheduleFromRunLoop(d, CFRunLoopGetCurrent(), Self.hidMode.rawValue)
            IOHIDDeviceClose(d, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        device = nil
        manager = nil
    }

    /// Sends one command and returns the 64-byte response (whose first two bytes echo the command).
    public func query(_ cmd: UInt16, _ params: [UInt8] = []) throws -> [UInt8] {
        try onThread { try self.queryOnThread(cmd, params, retry: true) }
    }

    private func queryOnThread(_ cmd: UInt16, _ params: [UInt8], retry: Bool) throws -> [UInt8] {
        let d = try openDevice()
        var pkt = [UInt8](repeating: 0, count: 64)
        pkt[0] = UInt8(cmd & 0xFF)
        pkt[1] = UInt8(cmd >> 8)
        for (i, p) in params.prefix(62).enumerated() { pkt[2 + i] = p }
        response = nil
        let r = IOHIDDeviceSetReport(d, kIOHIDReportTypeOutput, 0, pkt, pkt.count)
        guard r == kIOReturnSuccess else {
            dropDevice()                                   // dongle replugged / device gone: reopen once
            if retry { return try queryOnThread(cmd, params, retry: false) }
            throw SpathaConfigError.writeFailed(r)
        }
        let deadline = Date().addingTimeInterval(1.5)
        while Date() < deadline {
            CFRunLoopRunInMode(Self.hidMode, 0.05, true)
            guard let resp = response, resp.count >= 2 else { continue }
            if resp[0] == 0xFF && resp[1] == 0xAA { throw SpathaConfigError.asleep }
            if resp[0] == pkt[0] && resp[1] == pkt[1] { return resp }
            response = nil                                 // stale report for another command
        }
        throw SpathaConfigError.noResponse(cmd)
    }

    // MARK: reads

    public func readSettings() throws -> DeviceSettings {
        let r = try query(0x0412, [0])
        func u16(_ i: Int) -> Int { Int(r[i]) | Int(r[i + 1]) << 8 }
        let dpi = (0..<4).map { u16(4 + 2 * $0) * 50 + 50 }
        let rate = u16(12), resp = u16(14)
        return DeviceSettings(dpi: dpi,
                              pollingHz: Self.pollingRates[min(rate & 0x07, 3)],
                              debounceMs: Self.debounceTimes[min(resp, 7)],
                              angleSnapping: u16(16) != 0)
    }

    public func readLED(_ zone: LEDZone) throws -> LEDState {
        let r = try query(0x0312, [UInt8(zone == .all ? 0 : zone.rawValue)])
        return LEDState(mode: Int(r[4]), brightness: Int(r[5]), r: Int(r[6]), g: Int(r[7]), b: Int(r[8]),
                        direction: Int(r[10]), speed: Int(r[12]) == 0 ? 7 : Int(r[12]))
    }

    // MARK: writes (take effect immediately; call save() to keep them)

    /// Field 0-3 = DPI stage, 4 = polling rate, 5 = debounce, 6 = angle snapping.
    @discardableResult
    private func setSetting(_ field: UInt8, _ value: Int) throws -> [UInt8] {
        try query(0x3151, [field, 0, UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF)])
    }

    public func setDPI(stage: Int, dpi: Int) throws {
        precondition((0..<4).contains(stage))
        let clamped = min(max(dpi, Self.dpiRange.lowerBound), Self.dpiRange.upperBound)
        try setSetting(UInt8(stage), (clamped - 50) / 50)
    }

    public func setPollingRate(_ hz: Int) throws {
        guard let i = Self.pollingRates.firstIndex(of: hz) else { return }
        try setSetting(4, i)
    }

    public func setDebounce(_ ms: Int) throws {
        guard let i = Self.debounceTimes.firstIndex(of: ms) else { return }
        try setSetting(5, i)
    }

    public func setAngleSnapping(_ on: Bool) throws { try setSetting(6, on ? 1 : 0) }

    /// Params: zone, 0, mode, brightness 0-100, r, g, b, 0, direction, 0, speed.
    public func setLED(_ zone: LEDZone, _ s: LEDState) throws {
        try query(0x2851, [UInt8(zone.rawValue), 0, UInt8(s.mode), UInt8(min(max(s.brightness, 0), 100)),
                           UInt8(s.r & 0xFF), UInt8(s.g & 0xFF), UInt8(s.b & 0xFF),
                           0, UInt8(s.direction & 0xFF), 0, UInt8(s.speed & 0xFF)])
    }

    public func save() throws { _ = try query(0x0350) }

    // MARK: button setup

    /// The eight extra buttons and the F-keys spatha4mac expects them to send:
    /// ASUS source code, where its binding shows up in GET_BUTTONS (group, slot), HID key usage.
    public static let fkeyPlan: [(name: String, src: UInt8, group: Int, slot: Int, key: UInt8)] = [
        ("Thumb 1", 0xEC, 1, 2, 0x68), ("Thumb 2", 0xEF, 1, 5, 0x69),     // F13, F14
        ("Thumb 3", 0xEB, 1, 1, 0x6A), ("Thumb 4", 0xEE, 1, 4, 0x6B),     // F15, F16
        ("Thumb 5", 0xEA, 1, 0, 0x6C), ("Thumb 6", 0xED, 1, 3, 0x6D),     // F17, F18
        ("Top front", 0xE5, 0, 4, 0x6E), ("Top back", 0xE4, 0, 3, 0x6F),  // F19, F20
    ]

    /// Buttons from `fkeyPlan` that don't currently send their F-key.
    public func unprogrammedButtons() throws -> [String] {
        let groups = [try query(0x0512, [0]), try query(0x0512, [1])]
        return Self.fkeyPlan.filter { b in
            let r = groups[b.group]
            return !(r[4 + 2 * b.slot] == b.key && r[5 + 2 * b.slot] == 0)
        }.map(\.name)
    }

    /// Binds the eight extra buttons to F13–F20 (replacing whatever they did before),
    /// verifies the result and saves it to the mouse's memory.
    public func programFKeys() throws {
        for b in Self.fkeyPlan { _ = try query(0x2151, [0, 0, b.src, 1, b.key, 0]) }
        let left = try unprogrammedButtons()
        guard left.isEmpty else { throw SpathaConfigError.verifyFailed(left.joined(separator: ", ")) }
        try save()
    }
}
