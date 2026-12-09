import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

// MARK: - Built-in macOS commands

public enum SystemCommand: String, CaseIterable, Identifiable, Sendable {
    // desktop & windows
    case missionControl, appWindows, showDesktop, apps, spaceLeft, spaceRight
    // system
    case spotlight, emoji, lockScreen, sleepDisplay, forceQuit
    // screenshots
    case screenshotArea, screenshotWindow, screenshotTools
    // media & hardware
    case playPause, nextTrack, previousTrack, volumeUp, volumeDown, mute, brightnessUp, brightnessDown

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .missionControl: return "Mission Control"
        case .appWindows: return "App windows"
        case .showDesktop: return "Show desktop"
        case .apps: return "Apps"
        case .spaceLeft: return "Previous desktop"
        case .spaceRight: return "Next desktop"
        case .spotlight: return "Spotlight"
        case .emoji: return "Emoji & symbols"
        case .lockScreen: return "Lock screen"
        case .sleepDisplay: return "Sleep display"
        case .forceQuit: return "Force quit apps"
        case .screenshotArea: return "Screenshot area"
        case .screenshotWindow: return "Screenshot window"
        case .screenshotTools: return "Screenshot & recording tools"
        case .playPause: return "Play / pause"
        case .nextTrack: return "Next track"
        case .previousTrack: return "Previous track"
        case .volumeUp: return "Volume up"
        case .volumeDown: return "Volume down"
        case .mute: return "Mute"
        case .brightnessUp: return "Brightness up"
        case .brightnessDown: return "Brightness down"
        }
    }

    public var symbol: String {
        switch self {
        case .missionControl: return "rectangle.3.group"
        case .appWindows: return "macwindow.on.rectangle"
        case .showDesktop: return "menubar.dock.rectangle"
        case .apps: return "square.grid.3x3"
        case .spaceLeft: return "arrow.left.square"
        case .spaceRight: return "arrow.right.square"
        case .spotlight: return "magnifyingglass"
        case .emoji: return "face.smiling"
        case .lockScreen: return "lock"
        case .sleepDisplay: return "moon"
        case .forceQuit: return "xmark.octagon"
        case .screenshotArea: return "camera.viewfinder"
        case .screenshotWindow: return "macwindow"
        case .screenshotTools: return "camera"
        case .playPause: return "playpause"
        case .nextTrack: return "forward"
        case .previousTrack: return "backward"
        case .volumeUp: return "speaker.plus"
        case .volumeDown: return "speaker.minus"
        case .mute: return "speaker.slash"
        case .brightnessUp: return "sun.max"
        case .brightnessDown: return "sun.min"
        }
    }

    public static let groups: [(String, [SystemCommand])] = [
        ("Desktop & windows", [.missionControl, .appWindows, .showDesktop, .apps, .spaceLeft, .spaceRight]),
        ("System", [.spotlight, .emoji, .lockScreen, .sleepDisplay, .forceQuit]),
        ("Screenshots", [.screenshotArea, .screenshotWindow, .screenshotTools]),
        ("Media", [.playPause, .nextTrack, .previousTrack, .volumeUp, .volumeDown, .mute]),
        ("Display", [.brightnessUp, .brightnessDown]),
    ]

    enum Kind {
        case keys(CGKeyCode, CGEventFlags)   // held while the button is held
        case media(Int32)                    // NX_KEYTYPE_*, held while the button is held
        case run(() -> Void)                 // fire once on press
    }

    var kind: Kind {
        switch self {
        case .missionControl: return .keys(126, .maskControl)    // ⌃↑
        // macOS's default shortcuts (System Settings → Keyboard → Mission Control). Launching the
        // Mission Control app binary (with or without the 2/1 argument) does nothing on current macOS.
        case .appWindows: return .keys(125, .maskControl)        // ⌃↓
        case .showDesktop: return .keys(103, [])                 // F11
        case .apps: return .run { Self.openApp("/System/Applications/Apps.app") }
        case .spaceLeft: return .keys(123, .maskControl)
        case .spaceRight: return .keys(124, .maskControl)
        case .spotlight: return .keys(49, .maskCommand)
        case .emoji: return .keys(49, [.maskControl, .maskCommand])
        case .lockScreen: return .keys(12, [.maskControl, .maskCommand])
        case .sleepDisplay: return .run { Self.launch("/usr/bin/pmset", ["displaysleepnow"]) }
        case .forceQuit: return .keys(53, [.maskCommand, .maskAlternate])
        case .screenshotArea: return .keys(21, [.maskCommand, .maskShift])
        case .screenshotWindow: return .run { Self.launch("/usr/sbin/screencapture", ["-iWU"]) }
        case .screenshotTools: return .keys(23, [.maskCommand, .maskShift])
        case .playPause: return .media(16)
        case .nextTrack: return .media(17)
        case .previousTrack: return .media(18)
        case .volumeUp: return .media(0)
        case .volumeDown: return .media(1)
        case .mute: return .media(7)
        case .brightnessUp: return .media(2)
        case .brightnessDown: return .media(3)
        }
    }

    static func launch(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
    }

    static func openApp(_ path: String) {
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init())
    }
}

// MARK: - Action

/// What a remappable button does on the Mac. Stored as a string in actions.json.
public enum ButtonAction: Equatable, Sendable {
    case none
    case keys(CGKeyCode, CGEventFlags)       // keyboard shortcut, e.g. ⌘C
    case mouse(Int64)                        // CG mouse button number: 2 = middle, 3 = back, 4 = forward
    case sideScroll                          // while held, the wheel scrolls sideways
    case gesture                             // hold and swipe: ←/→ desktops, ↑ Mission Control, ↓ app windows
    case system(SystemCommand)
    case openApp(String)                     // path to .app
    case shell(String)

    /// Parses "cmd+c", "f5", "key105", "mouse:back", "system:missionControl", "app:/Applications/X.app", "shell:…".
    public init?(_ text: String) {
        let raw = text.trimmingCharacters(in: .whitespaces)
        let t = raw.lowercased()
        if t.isEmpty || t == "none" { self = .none; return }
        if t.hasPrefix("system:") {
            guard let c = SystemCommand(rawValue: String(raw.dropFirst(7))) else { return nil }
            self = .system(c); return
        }
        if t.hasPrefix("app:") { self = .openApp(String(raw.dropFirst(4))); return }
        if t.hasPrefix("shell:") { self = .shell(String(raw.dropFirst(6))); return }
        switch t {
        case "mouse:back": self = .mouse(3); return
        case "mouse:forward": self = .mouse(4); return
        case "mouse:middle": self = .mouse(2); return
        case "mouse:sidescroll": self = .sideScroll; return
        case "mouse:gesture": self = .gesture; return
        default: break
        }
        var flags: CGEventFlags = []
        var key: CGKeyCode?
        for part in t.split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch part {
            case "cmd", "command", "⌘": flags.insert(.maskCommand)
            case "shift", "⇧": flags.insert(.maskShift)
            case "opt", "option", "alt", "⌥": flags.insert(.maskAlternate)
            case "ctrl", "control", "⌃": flags.insert(.maskControl)
            case "fn": flags.insert(.maskSecondaryFn)
            default:
                guard key == nil, let k = KeyCodes.code(for: part) else { return nil }
                key = k
            }
        }
        guard let key else { return nil }
        self = .keys(key, flags)
    }

    public var text: String {
        switch self {
        case .none: return ""
        case .mouse(2): return "mouse:middle"
        case .mouse(3): return "mouse:back"
        case .mouse(4): return "mouse:forward"
        case .mouse(let n): return "mouse:\(n)"
        case .sideScroll: return "mouse:sidescroll"
        case .gesture: return "mouse:gesture"
        case .system(let c): return "system:\(c.rawValue)"
        case .openApp(let p): return "app:\(p)"
        case .shell(let s): return "shell:\(s)"
        case .keys(let k, let f):
            var parts: [String] = []
            if f.contains(.maskControl) { parts.append("ctrl") }
            if f.contains(.maskAlternate) { parts.append("opt") }
            if f.contains(.maskShift) { parts.append("shift") }
            if f.contains(.maskCommand) { parts.append("cmd") }
            parts.append(KeyCodes.name(for: k) ?? "key\(k)")
            return parts.joined(separator: "+")
        }
    }

    /// Short human label, e.g. "⌘C", "Mission Control", "Safari".
    public var display: String {
        switch self {
        case .none: return "Nothing"
        case .mouse(2): return "Middle click"
        case .mouse(3): return "Back"
        case .mouse(4): return "Forward"
        case .mouse(let n): return "Mouse \(n)"
        case .sideScroll: return "Hold to side-scroll"
        case .gesture: return "Gesture button"
        case .system(let c): return c.title
        case .openApp(let p): return FileManager.default.displayName(atPath: p).replacingOccurrences(of: ".app", with: "")
        case .shell(let s): return s.isEmpty ? "Shell command" : s
        case .keys(let k, let f): return KeyCodes.glyphs(f) + KeyCodes.label(for: k)
        }
    }

    public var symbol: String {
        switch self {
        case .none: return "circle.dashed"
        case .mouse: return "computermouse"
        case .sideScroll: return "arrow.left.and.right"
        case .gesture: return "hand.draw"
        case .system(let c): return c.symbol
        case .openApp: return "app"
        case .shell: return "terminal"
        case .keys: return "keyboard"
        }
    }
}

/// macOS virtual key codes (kVK_*).
public enum KeyCodes {
    static let table: [String: CGKeyCode] = {
        var t: [String: CGKeyCode] = [
            "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
            "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21,
            "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31,
            "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "'": 39, "k": 40,
            ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49,
            "`": 50, "delete": 51, "escape": 53, "forwarddelete": 117, "home": 115, "end": 119,
            "pageup": 116, "pagedown": 121, "left": 123, "right": 124, "down": 125, "up": 126,
            "keypadenter": 76,
        ]
        for (i, c) in fkeyCodes.enumerated() { t["f\(i + 1)"] = c }
        t["enter"] = 36; t["esc"] = 53; t["backspace"] = 51
        return t
    }()

    /// kVK_F1 … kVK_F20
    public static let fkeyCodes: [CGKeyCode] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111,
                                                105, 107, 113, 106, 64, 79, 80, 90]

    public static func code(for name: String) -> CGKeyCode? {
        if name.hasPrefix("key"), let n = UInt16(name.dropFirst(3)) { return n }
        return table[name]
    }

    public static func name(for code: CGKeyCode) -> String? {
        let preferred = ["return", "escape", "delete"]
        let names = table.filter { $0.value == code }.map(\.key)
        return names.first { preferred.contains($0) } ?? names.sorted().first
    }

    static let glyphNames: [String: String] = [
        "return": "↩", "escape": "⎋", "delete": "⌫", "forwarddelete": "⌦", "tab": "⇥", "space": "Space",
        "left": "←", "right": "→", "up": "↑", "down": "↓", "home": "↖", "end": "↘", "pageup": "⇞", "pagedown": "⇟",
        "keypadenter": "⌤",
    ]

    public static func label(for code: CGKeyCode) -> String {
        guard let n = name(for: code) else { return "Key \(code)" }
        return glyphNames[n] ?? n.uppercased()
    }

    public static func glyphs(_ f: CGEventFlags) -> String {
        var s = ""
        if f.contains(.maskControl) { s += "⌃" }
        if f.contains(.maskAlternate) { s += "⌥" }
        if f.contains(.maskShift) { s += "⇧" }
        if f.contains(.maskCommand) { s += "⌘" }
        return s
    }
}

// MARK: - Config

/// The 8 buttons the mouse is programmed to send as F13–F20, and what each does.
public struct ActionConfig: Codable, Equatable {
    public var actions: [String: String]       // "F13" -> "cmd+c"

    public static let defaults = ActionConfig(actions: [
        "F13": "cmd+c", "F14": "cmd+v", "F15": "", "F16": "cmd+s",
        "F17": "", "F18": "", "F19": "mouse:forward", "F20": "mouse:back",
    ])

    public static var url: URL {
        AppPaths.support.appendingPathComponent("actions.json")
    }

    public static func load() -> ActionConfig {
        guard let data = try? Data(contentsOf: url),
              let c = try? JSONDecoder().decode(ActionConfig.self, from: data) else { return defaults }
        return c
    }

    public func save() throws {
        try FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(self).write(to: Self.url)
    }

    public func action(for key: String) -> ButtonAction { ButtonAction(actions[key] ?? "") ?? .none }
    public mutating func set(_ action: ButtonAction, for key: String) { actions[key] = action.text }
}

// MARK: - Key suppressor

/// Swallows F13–F20 system-wide so apps never see the mouse's raw button keys (Excel, for one,
/// types them as a "?" box). spatha4mac reads the presses straight from the HID device, so it still
/// gets them. Macs have no physical F13–F20, so in practice only the Spatha sends these.
public final class KeySuppressor {
    public static let codes: Set<Int64> = Set(KeyCodes.fkeyCodes[12...19].map { Int64($0) })

    public var enabled = true
    public private(set) var active = false
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    public init() {}

    /// Installs the event tap. Needs Accessibility / Input Monitoring; returns false if refused.
    @discardableResult
    public func start() -> Bool {
        guard tap == nil else { return active }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: { _, type, event, ctx in
            guard let ctx else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<KeySuppressor>.fromOpaque(ctx).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = me.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            if me.enabled, KeySuppressor.codes.contains(event.getIntegerValueField(.keyboardEventKeycode)) {
                return nil
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: ctx) else { return false }
        tap = t
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        active = true
        return true
    }
}

// MARK: - Side scroll

/// While a "hold to side-scroll" button is held, turns vertical wheel scrolling into horizontal
/// scrolling (same direction mapping as Shift-scroll). Rewrites the wheel events in place via a
/// session event tap, so it works in every app and leaves Shift and clicks alone.
public final class SideScroll {
    public static let shared = SideScroll()

    /// Set by the remapper on button down / up.
    public var held = false {
        didSet { if held { start() } }
    }
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    private init() {}

    @discardableResult
    public func start() -> Bool {
        if tap != nil { return true }
        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: { _, type, event, ctx in
            guard let ctx else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<SideScroll>.fromOpaque(ctx).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = me.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            } else if type == .scrollWheel, me.held {
                SideScroll.rotate(event)
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: ctx) else { return false }
        tap = t
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        return true
    }

    /// Moves the vertical deltas to the horizontal axis (line, fixed-point and pixel forms).
    static func rotate(_ e: CGEvent) {
        let line = e.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let fixed = e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
        let point = e.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
        guard line != 0 || fixed != 0 || point != 0 else { return }
        e.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: line)
        e.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: fixed)
        e.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: point)
        e.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: 0)
        e.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: 0)
        e.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: 0)
    }
}

// MARK: - Gesture button

/// Logitech-style gesture button: while held, the cursor stays put and a mouse swipe runs a
/// command — left/right switch desktops, up opens Mission Control, down shows the app's windows.
/// One swipe per press, like Logitech's: further movement is ignored until the button is released.
public final class GestureButton {
    public enum Direction: String, Sendable { case left, right, up, down }

    public static let shared = GestureButton()
    /// Movement (in mouse deltas) needed to count as a swipe.
    public var threshold: Double = 220

    public var held = false {
        didSet { guard held != oldValue else { return }; held ? begin() : end() }
    }
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var dx = 0.0, dy = 0.0
    private var fired = false
    private var safety: DispatchWorkItem?

    private init() {}

    public static func command(for d: Direction) -> SystemCommand {
        switch d {
        case .left: return .spaceLeft
        case .right: return .spaceRight
        case .up: return .missionControl
        case .down: return .appWindows
        }
    }

    private func begin() {
        installTap()
        dx = 0; dy = 0; fired = false
        CGAssociateMouseAndMouseCursorPosition(0)        // freeze the cursor; deltas still arrive
        // never leave the cursor frozen if the button-up is lost (sleep, disconnect)
        let work = DispatchWorkItem { [weak self] in self?.held = false }
        safety = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: work)
    }

    private func end() {
        safety?.cancel(); safety = nil
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    private func installTap() {
        guard tap == nil else { return }
        let types: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        let mask = types.reduce(CGEventMask(0)) { $0 | CGEventMask(1 << $1.rawValue) }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                        eventsOfInterest: mask, callback: { _, type, event, ctx in
            guard let ctx else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<GestureButton>.fromOpaque(ctx).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = me.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            } else if me.held {
                me.moved(Double(event.getIntegerValueField(.mouseEventDeltaX)),
                         Double(event.getIntegerValueField(.mouseEventDeltaY)))
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: ctx) else { return }
        tap = t
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
    }

    private func moved(_ x: Double, _ y: Double) {
        guard !fired else { return }
        dx += x; dy += y
        let d: Direction
        if abs(dx) >= threshold, abs(dx) > abs(dy) * 1.5 { d = dx > 0 ? .right : .left }
        else if abs(dy) >= threshold, abs(dy) > abs(dx) * 1.5 { d = dy > 0 ? .down : .up }
        else { return }
        fired = true
        let c = GestureButton.command(for: d)
        Remapper.perform(.system(c), down: true)
        Remapper.perform(.system(c), down: false)
    }
}

// MARK: - Shortcut capture

/// Captures one shortcut at the HID level while recording, before macOS acts on reserved
/// combinations like ⌘Tab, ⌘Space or ⌃↑, and swallows the key so nothing else fires.
/// Modifier changes pass through untouched (swallowing them could leave modifiers stuck).
public final class ShortcutCapture {
    public var onFlags: ((CGEventFlags) -> Void)?
    public var onKey: ((CGKeyCode, CGEventFlags) -> Void)?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var swallowUp: Set<Int64> = []

    public init() {}

    @discardableResult
    public func start() -> Bool {
        stop()
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
        let mask = types.reduce(CGEventMask(0)) { $0 | CGEventMask(1 << $1.rawValue) }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        guard let t = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: mask, callback: { _, type, event, ctx in
            guard let ctx else { return Unmanaged.passUnretained(event) }
            return Unmanaged<ShortcutCapture>.fromOpaque(ctx).takeUnretainedValue().handle(type, event)
        }, userInfo: ctx) else { return false }
        tap = t
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        return true
    }

    public func stop() {
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false) }
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        tap = nil
        source = nil
    }

    deinit { stop() }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let mods = event.flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])
        switch type {
        case .flagsChanged:
            onFlags?(mods)
            return Unmanaged.passUnretained(event)
        case .keyDown:
            if KeySuppressor.codes.contains(code) { return Unmanaged.passUnretained(event) }   // the Spatha's own keys
            swallowUp.insert(code)
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 { onKey?(CGKeyCode(code), mods) }
            return nil
        case .keyUp:
            return swallowUp.remove(code) != nil ? nil : Unmanaged.passUnretained(event)
        default:
            return Unmanaged.passUnretained(event)
        }
    }
}

// MARK: - Remapper

/// Turns the mouse's F13–F24 presses into real Mac actions by posting events.
public final class Remapper {
    public var config: ActionConfig
    public var enabled = true
    public var onPerform: ((String, ButtonAction) -> Void)?
    private var held: [String: ButtonAction] = [:]

    public init(config: ActionConfig) { self.config = config }

    public static var canPost: Bool { CGPreflightPostEventAccess() }

    @discardableResult
    public static func requestPostAccess() -> Bool { CGRequestPostEventAccess() }

    /// F-key name for a Spatha key event ("F13"…"F24"), or nil if it isn't one.
    public static func fkey(for ev: InputEvent) -> String? {
        guard ev.kind == .key, (0x68...0x73).contains(ev.code) else { return nil }
        return "F\(ev.code - 0x68 + 13)"
    }

    public func handle(_ ev: InputEvent) {
        guard let key = Self.fkey(for: ev) else { return }
        if ev.value != 0 {
            guard enabled else { return }
            let action = config.action(for: key)
            held[key] = action
            Self.perform(action, down: true)
            onPerform?(key, action)
        } else if let action = held.removeValue(forKey: key) {
            Self.perform(action, down: false)
        }
    }

    public static func perform(_ action: ButtonAction, down: Bool) {
        switch action {
        case .none:
            return
        case .keys(let code, let flags):
            postKey(code, flags, down)
        case .mouse(let button):
            postMouse(button, down)
        case .sideScroll:
            SideScroll.shared.held = down
        case .gesture:
            GestureButton.shared.held = down
        case .system(let c):
            switch c.kind {
            case .keys(let code, let flags): postKey(code, flags, down)
            case .media(let k): postMedia(k, down)
            case .run(let f): if down { f() }
            }
        case .openApp(let path):
            if down { SystemCommand.openApp(path) }
        case .shell(let cmd):
            if down, !cmd.isEmpty { SystemCommand.launch("/bin/zsh", ["-lc", cmd]) }
        }
    }

    /// Modifier keys in press order, with their virtual key codes.
    static let modifierKeys: [(CGEventFlags, CGKeyCode)] = [
        (.maskControl, 59), (.maskAlternate, 58), (.maskShift, 56), (.maskCommand, 55),
    ]

    /// Posts a shortcut the way a real keyboard does: modifiers down, key, modifiers up.
    /// Arrow/navigation keys carry the Fn (and arrows the numeric-pad) flag on real hardware;
    /// without them macOS ignores e.g. ⌃→ for switching desktops.
    static func postKey(_ code: CGKeyCode, _ flags: CGEventFlags, _ down: Bool) {
        let src = CGEventSource(stateID: .hidSystemState)
        var keyFlags = flags
        if (123...126).contains(code) { keyFlags.formUnion([.maskSecondaryFn, .maskNumericPad]) }
        if [115, 116, 117, 119, 121].contains(code) { keyFlags.insert(.maskSecondaryFn) }

        func send(_ k: CGKeyCode, _ isDown: Bool, _ f: CGEventFlags) {
            guard let e = CGEvent(keyboardEventSource: src, virtualKey: k, keyDown: isDown) else { return }
            e.flags = f
            e.post(tap: .cghidEventTap)
        }

        let mods = modifierKeys.filter { flags.contains($0.0) }
        if down {
            var held: CGEventFlags = []
            for (f, k) in mods { held.insert(f); send(k, true, held) }
            send(code, true, keyFlags)
        } else {
            send(code, false, keyFlags)
            var held = flags
            for (f, k) in mods.reversed() { held.remove(f); send(k, false, held) }
        }
    }

    static func postMouse(_ button: Int64, _ down: Bool) {
        let src = CGEventSource(stateID: .hidSystemState)
        let loc = CGEvent(source: nil)?.location ?? .zero
        guard let e = CGEvent(mouseEventSource: src, mouseType: down ? .otherMouseDown : .otherMouseUp,
                              mouseCursorPosition: loc, mouseButton: CGMouseButton(rawValue: UInt32(button)) ?? .center)
        else { return }
        e.setIntegerValueField(.mouseEventButtonNumber, value: button)
        e.post(tap: .cghidEventTap)
    }

    /// Media / brightness keys are NX system-defined events (subtype 8).
    static func postMedia(_ key: Int32, _ down: Bool) {
        let state = down ? 0xA : 0xB
        let data1 = (Int(key) << 16) | (state << 8)
        let ev = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                    modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                                    timestamp: 0, windowNumber: 0, context: nil,
                                    subtype: 8, data1: data1, data2: -1)
        ev?.cgEvent?.post(tap: .cghidEventTap)
    }
}
