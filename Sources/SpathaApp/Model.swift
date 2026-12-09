import ApplicationServices
import AppKit
import Observation
import ServiceManagement
import SpathaCore
import SwiftUI

// MARK: - Physical layout

struct PhysicalButton: Identifiable, Hashable {
    let id: String
    let name: String
    let location: String
    let prompt: String
}

let physicalButtons: [PhysicalButton] = [
    .init(id: "left", name: "Left click", location: "", prompt: "Click the LEFT button"),
    .init(id: "right", name: "Right click", location: "", prompt: "Click the RIGHT button"),
    .init(id: "middle", name: "Wheel click", location: "", prompt: "Press the scroll WHEEL down (click it)"),
    .init(id: "wheelUp", name: "Wheel up", location: "", prompt: "Scroll the wheel UP one notch"),
    .init(id: "wheelDown", name: "Wheel down", location: "", prompt: "Scroll the wheel DOWN one notch"),
    .init(id: "top1", name: "Front small", location: "Beside left click, front", prompt: "Press the small button beside the left click, FRONT one"),
    .init(id: "top2", name: "Back small", location: "Beside left click, back", prompt: "Press the small button beside the left click, BACK one"),
    .init(id: "dpi", name: "DPI", location: "", prompt: "Press the DPI button (just below the wheel)"),
    .init(id: "side1", name: "Thumb 1", location: "Top row, front", prompt: "Press side button 1 (top row, front)"),
    .init(id: "side2", name: "Thumb 2", location: "Top row, back", prompt: "Press side button 2 (top row, back)"),
    .init(id: "side3", name: "Thumb 3", location: "Middle row, front", prompt: "Press side button 3 (middle row, front)"),
    .init(id: "side4", name: "Thumb 4", location: "Middle row, back", prompt: "Press side button 4 (middle row, back)"),
    .init(id: "side5", name: "Thumb 5", location: "Bottom row, front", prompt: "Press side button 5 (bottom row, front)"),
    .init(id: "side6", name: "Thumb 6", location: "Bottom row, back", prompt: "Press side button 6 (bottom row, back)"),
]

func physical(_ id: String) -> PhysicalButton { physicalButtons.first { $0.id == id }! }

/// The key each non-standard button is programmed to send (see apply_fkeys.py).
let fkeyFor: [String: String] = [
    "side1": "F13", "side2": "F14", "side3": "F15", "side4": "F16",
    "side5": "F17", "side6": "F18", "top1": "F19", "top2": "F20",
]
let remappable = ["side1", "side2", "side3", "side4", "side5", "side6", "top1", "top2"]

/// What a physical button was observed to send (button check).
struct Captured: Equatable {
    let id: String
    let label: String
}

enum ActionType: String, CaseIterable, Identifiable {
    case shortcut = "Shortcut", system = "System", mouse = "Mouse", app = "App", shell = "Shell", none = "None"
    var id: String { rawValue }

    init(_ a: ButtonAction) {
        switch a {
        case .keys: self = .shortcut
        case .system: self = .system
        case .mouse, .sideScroll, .gesture: self = .mouse
        case .openApp: self = .app
        case .shell: self = .shell
        case .none: self = .none
        }
    }
}

enum ButtonState { case idle, target, mapped, silent, lit }

enum Page: String, CaseIterable, Identifiable {
    case buttons = "Buttons", dpi = "DPI & Performance", lighting = "Lighting"
    var id: String { rawValue }
}

/// Start at login: a LaunchAgent inside the bundle that launches the app with --background.
enum Login {
    static let service = SMAppService.agent(plistName: "org.nofriction.spatha4mac.agent.plist")
}

// MARK: - Model

@MainActor @Observable
final class AppModel {
    // device
    var interfaces: [InterfaceStatus] = []
    var canPost = Remapper.canPost
    var connected: Bool { !interfaces.isEmpty }
    var canListen: Bool { interfaces.contains { $0.name == "mouse" && $0.ok } }
    var inputBlocked: Bool { interfaces.contains { UInt32(bitPattern: $0.openResult) == 0xE00002C5 } }

    // actions
    var actions: ActionConfig
    var selected = "side1"
    var editorType: ActionType = .shortcut
    var lastAction: String?
    var lit: Set<String> = []

    // shortcut recording
    var recordingKey: String?
    var liveFlags: CGEventFlags = []
    @ObservationIgnored private var recMonitor: Any?
    @ObservationIgnored private var capture: ShortcutCapture?

    // button check (diagnostics)
    var wizardActive = false
    var step = 0
    var mapping: [String: Captured] = [:]          // physical id -> event it produced
    var skipped: Set<String> = []
    var savedPath: String?
    var log: [String] = []
    @ObservationIgnored private var ignoreUntil = Date.distantPast

    // background / menu bar
    var remapEnabled = UserDefaults.standard.object(forKey: "remapEnabled") as? Bool ?? true {
        didSet {
            remapper.enabled = remapEnabled
            if !remapEnabled { SideScroll.shared.held = false; GestureButton.shared.held = false }
            suppressor.enabled = remapEnabled
            UserDefaults.standard.set(remapEnabled, forKey: "remapEnabled")
        }
    }
    var loginStatus: SMAppService.Status = Login.service.status
    @ObservationIgnored var openWindowAction: OpenWindowAction?
    @ObservationIgnored private var watcher: DeviceWatcher?
    @ObservationIgnored private let suppressor = KeySuppressor()
    var suppressing = false

    // on-board settings (DPI, performance, lighting)
    var page: Page = .buttons { didSet { if page != .buttons { stopRecording() } } }
    var settings: DeviceSettings?
    var leds: [LEDZone: LEDState] = [:]
    var ledZone: LEDZone = .all
    var configError: String?
    /// Extra buttons that don't send their F-key yet (fresh mouse, or reconfigured in Armoury Crate).
    var unprogrammed: [String] = []
    var settingUp = false
    var configStatus: String?
    @ObservationIgnored let config = SpathaConfig()
    @ObservationIgnored private let configQueue = DispatchQueue(label: "org.nofriction.spatha4mac.config-ops")
    @ObservationIgnored private var saveWork: DispatchWorkItem?
    @ObservationIgnored private var ledWork: DispatchWorkItem?

    @ObservationIgnored private var monitor: InputMonitor?
    @ObservationIgnored private let remapper: Remapper
    @ObservationIgnored private var permTimer: Timer?
    @ObservationIgnored private let start = Date()
    let mapURL: URL

    init(mapURL: URL) {
        self.mapURL = mapURL
        let cfg = ActionConfig.load()
        actions = cfg
        remapper = Remapper(config: cfg)
        loadMap()
        remapper.onPerform = { [weak self] key, action in
            guard action != .none else { return }
            MainActor.assumeIsolated {
                self?.lastAction = "\(key) → \(action.display)"
                self?.appendLive("  performed \(key) → \(action.text)")
            }
        }
        remapper.enabled = remapEnabled
        suppressor.enabled = remapEnabled
        startSuppressor()
        select("side1")
        connect()
        // a recorder left armed would keep button actions paused; cancel it when the user leaves
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stopRecording() }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stopRecording() }
        }
        let w = DeviceWatcher()
        w.onChange = { [weak self] in MainActor.assumeIsolated { self?.connect() } }
        watcher = w
        permTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.canPost = Remapper.canPost
                if self?.suppressing == false { self?.startSuppressor() }   // retry once permission arrives
                self?.loginStatus = Login.service.status
            }
        }
    }

    // MARK: device

    func connect() {
        monitor = nil
        let m = InputMonitor()
        m.onEvent = { [weak self] ev in MainActor.assumeIsolated { self?.handle(ev) } }
        interfaces = m.start()
        monitor = m
        loadConfig()
        appendLive("connect: " + interfaces.map { "\($0.name)=\($0.resultText)" }.joined(separator: ", ")
                   + " | canPost=\(Remapper.canPost) axTrusted=\(AXIsProcessTrusted())")
    }

    func handle(_ ev: InputEvent) {
        let line = String(format: "%7.2f  %@ %@", ev.time.timeIntervalSince(start), ev.isPress ? "▼" : "▲", ev.label)
        log.insert(line, at: 0)
        if log.count > 300 { log.removeLast() }
        appendLive(line)

        if let fk = Remapper.fkey(for: ev), ev.isPress {
            appendLive("  remap \(fk): wizard=\(wizardActive) recording=\(recordingKey ?? "nil") action=\(actions.action(for: fk).text) canPost=\(Remapper.canPost)")
        }
        if !wizardActive {
            if recordingKey == nil { remapper.handle(ev) }
            // pressing a remappable button selects it in the editor
            if ev.isPress, let fk = Remapper.fkey(for: ev), let pid = fkeyFor.first(where: { $0.value == fk })?.key,
               recordingKey == nil {
                select(pid)
            }
        }

        let matches = mapping.filter { $0.value.id == ev.id }.map(\.key)
        if ev.kind == .wheel || ev.kind == .pan || ev.kind == .vendor {
            flash(matches)
        } else if ev.isPress {
            lit.formUnion(matches)
        } else {
            lit.subtract(matches)
        }

        if wizardActive { capture(ev) }
    }

    // MARK: actions

    var selectedKey: String { fkeyFor[selected] ?? "" }
    var selectedAction: ButtonAction { actions.action(for: selectedKey) }
    func action(for pid: String) -> ButtonAction { actions.action(for: fkeyFor[pid] ?? "") }

    func select(_ pid: String) {
        guard remappable.contains(pid) else { return }
        if recordingKey != nil { stopRecording() }
        selected = pid
        editorType = ActionType(selectedAction)
    }

    func setAction(_ a: ButtonAction) {
        actions.set(a, for: selectedKey)
        remapper.config = actions
        try? actions.save()
    }

    func setType(_ t: ActionType) {
        editorType = t
        guard ActionType(selectedAction) != t else { return }
        switch t {
        case .none: setAction(.none)
        case .mouse: setAction(.mouse(3))
        case .system: setAction(.system(.missionControl))
        case .shortcut: startRecording()
        case .app, .shell: break     // wait for the user to choose / type
        }
    }

    func test() {
        let a = selectedAction
        Remapper.perform(a, down: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { Remapper.perform(a, down: false) }
    }

    func requestAccessibility() {
        Remapper.requestPostAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func openInputMonitoring() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    private func startSuppressor() {
        suppressing = suppressor.start()
        appendLive("key suppressor (hide F13–F20 from apps): \(suppressing ? "active" : "not permitted")")
    }

    // MARK: on-board settings

    func loadConfig() {
        let cfg = config
        configQueue.async {
            do {
                let s = try cfg.readSettings()
                var l: [LEDZone: LEDState] = [:]
                for z in LEDZone.physical { l[z] = try cfg.readLED(z) }
                let missing = (try? cfg.unprogrammedButtons()) ?? []
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.unprogrammed = missing
                    self.settings = s
                    self.leds = l
                    self.configError = nil
                    if self.ledZone == .all, Set(l.values.map(\.mode)).count > 1 || Set(l.values.map { [$0.r, $0.g, $0.b] }).count > 1 {
                        self.ledZone = .logo           // zones differ: start on a single zone
                    }
                }
            } catch {
                DispatchQueue.main.async { [weak self] in self?.configError = error.localizedDescription }
            }
        }
    }

    /// Runs a write on the config queue, then saves to the mouse shortly after the last change.
    private func apply(_ op: @escaping (SpathaConfig) throws -> Void) {
        let cfg = config
        configStatus = "Applying…"
        configQueue.async {
            do {
                try op(cfg)
                DispatchQueue.main.async { [weak self] in self?.configError = nil; self?.scheduleSave() }
            } catch {
                DispatchQueue.main.async { [weak self] in
                    self?.configError = error.localizedDescription
                    self?.configStatus = nil
                    self?.loadConfig()                 // show what the mouse really has
                }
            }
        }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let cfg = config
        let work = DispatchWorkItem { [weak self] in
            self?.configQueue.async {
                let ok = (try? cfg.save()) != nil
                DispatchQueue.main.async { self?.configStatus = ok ? "Saved to mouse" : "Couldn't save to mouse" }
            }
        }
        saveWork = work
        configStatus = "Applied, saving…"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    /// One-time setup: make the extra buttons send F13–F20 and save that to the mouse.
    func setUpButtons() {
        let cfg = config
        settingUp = true
        configQueue.async {
            let result = Result { try cfg.programFKeys() }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.settingUp = false
                if case .failure(let e) = result { self.configError = e.localizedDescription }
                self.appendLive("button setup: " + (result.isSuccess ? "ok" : "failed"))
                self.loadConfig()
            }
        }
    }

    func setDPI(stage: Int, _ dpi: Int) {
        guard settings != nil else { return }
        let v = min(max((dpi + 25) / 50 * 50, SpathaConfig.dpiRange.lowerBound), SpathaConfig.dpiRange.upperBound)
        settings?.dpi[stage] = v
        apply { try $0.setDPI(stage: stage, dpi: v) }
    }

    /// Updates the shown value while dragging, without writing.
    func previewDPI(stage: Int, _ dpi: Int) {
        settings?.dpi[stage] = min(max((dpi + 25) / 50 * 50, 100), 19000)
    }

    func setPolling(_ hz: Int) { settings?.pollingHz = hz; apply { try $0.setPollingRate(hz) } }
    func setDebounce(_ ms: Int) { settings?.debounceMs = ms; apply { try $0.setDebounce(ms) } }
    func setSnapping(_ on: Bool) { settings?.angleSnapping = on; apply { try $0.setAngleSnapping(on) } }

    /// The state shown for the selected zone ("All lights" shows the logo's).
    var currentLED: LEDState? { leds[ledZone == .all ? .logo : ledZone] }

    func selectZone(_ z: LEDZone) {
        ledZone = z
    }

    /// Applies a lighting change to the selected zone. Coalesces rapid changes (colour wheel drags).
    func setLED(_ change: (inout LEDState) -> Void) {
        guard var state = currentLED else { return }
        change(&state)
        if let m = LEDMode(rawValue: state.mode), m.allZonesOnly { ledZone = .all }
        let zone = ledZone
        for z in (zone == .all ? LEDZone.physical : [zone]) { leds[z] = state }
        ledWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.apply { try $0.setLED(zone, state) } }
        ledWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    // MARK: windows & login

    func show(_ id: String) {
        NSApp.setActivationPolicy(.regular)
        openWindowAction?(id: id)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { NSApp.windows.first { $0.identifier?.rawValue == id }?.makeKeyAndOrderFront(nil) }
    }

    var startsAtLogin: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    func setStartsAtLogin(_ on: Bool) {
        do {
            if on { try Login.service.register() } else { try Login.service.unregister() }
        } catch {
            appendLive("login item \(on ? "register" : "unregister") failed: \(error.localizedDescription)")
        }
        loginStatus = Login.service.status
        if loginStatus == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    // MARK: shortcut recording

    /// Records at the HID level so reserved shortcuts (⌘Tab, ⌘Space, ⌃↑…) are captured
    /// instead of firing. Falls back to an in-window monitor if the event tap is refused.
    func startRecording() {
        stopRecording()
        recordingKey = selectedKey
        liveFlags = []
        let cap = ShortcutCapture()
        cap.onFlags = { [weak self] f in MainActor.assumeIsolated { self?.liveFlags = f } }
        cap.onKey = { [weak self] code, f in
            // finish after the tap callback returns
            DispatchQueue.main.async { self?.record(code, f) }
        }
        if cap.start() {
            capture = cap
        } else {
            recMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] e in
                MainActor.assumeIsolated {
                    guard let self else { return e }
                    let f = cgFlags(e.modifierFlags)
                    if e.type == .flagsChanged { self.liveFlags = f; return e }
                    self.record(e.keyCode, f)
                    return nil
                }
            }
        }
    }

    func stopRecording() {
        capture?.stop()
        capture = nil
        if let m = recMonitor { NSEvent.removeMonitor(m) }
        recMonitor = nil
        recordingKey = nil
        liveFlags = []
    }

    private func record(_ code: CGKeyCode, _ flags: CGEventFlags) {
        guard recordingKey != nil else { return }
        if code == 53 && flags.isEmpty { stopRecording(); return }                 // Esc cancels
        if KeyCodes.fkeyCodes[12...19].contains(code) { return }                    // the Spatha's own F13–F20
        setAction(.keys(code, flags.intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift])))
        editorType = .shortcut
        stopRecording()
    }

    // MARK: button check

    var current: PhysicalButton? { wizardActive && step < physicalButtons.count ? physicalButtons[step] : nil }

    func startWizard() {
        wizardActive = true; step = 0; mapping = [:]; skipped = []; savedPath = nil
    }

    func cancelWizard() {
        wizardActive = false
        loadMap()
    }

    func skip() {
        guard let t = current else { return }
        skipped.insert(t.id); mapping[t.id] = nil
        advance()
    }

    func back() {
        guard step > 0 else { return }
        step -= 1
        let id = physicalButtons[step].id
        mapping[id] = nil; skipped.remove(id)
    }

    private func capture(_ ev: InputEvent) {
        guard ev.isPress, ev.kind != .vendor, let target = current, Date() >= ignoreUntil else { return }
        let isWheelEvent = ev.kind == .wheel || ev.kind == .pan
        let isWheelStep = target.id == "wheelUp" || target.id == "wheelDown"
        if isWheelEvent != isWheelStep { return }
        if target.id == "wheelDown", mapping["wheelUp"]?.id == ev.id { return }
        if ev.id == "button 1" && target.id != "left" { return }
        mapping[target.id] = Captured(id: ev.id, label: ev.label)
        skipped.remove(target.id)
        flash([target.id])
        ignoreUntil = Date().addingTimeInterval(0.7)
        advance()
    }

    private func advance() {
        step += 1
        if step >= physicalButtons.count { saveMap(); wizardActive = false }
    }

    private func flash(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        lit.formUnion(ids)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.lit.subtract(ids) }
    }

    func state(of id: String) -> ButtonState {
        if lit.contains(id) { return .lit }
        if current?.id == id { return .target }
        if mapping[id] != nil { return .mapped }
        if skipped.contains(id) { return .silent }
        return .idle
    }

    // MARK: persistence

    private func loadMap() {
        mapping = [:]; skipped = []
        guard let data = try? Data(contentsOf: mapURL),
              let doc = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let buttons = doc["buttons"] as? [[String: Any]] else { return }
        for b in buttons {
            guard let pid = b["physical"] as? String else { continue }
            if let ev = b["event"] as? String {
                mapping[pid] = Captured(id: ev, label: (b["label"] as? String) ?? ev)
            } else if (b["note"] as? String) == "nothing received" {
                skipped.insert(pid)
            }
        }
    }

    func saveMap() {
        let buttons: [[String: Any]] = physicalButtons.map { b in
            var e: [String: Any] = ["physical": b.id, "name": b.name]
            if let ev = mapping[b.id] { e["event"] = ev.id; e["label"] = ev.label }
            else { e["event"] = NSNull(); e["note"] = skipped.contains(b.id) ? "nothing received" : "not tested" }
            return e
        }
        let doc: [String: Any] = [
            "captured": ISO8601DateFormatter().string(from: Date()),
            "interfaces": interfaces.map { "\($0.name): \($0.resultText)" },
            "buttons": buttons,
        ]
        do {
            try FileManager.default.createDirectory(at: mapURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: doc, options: [.prettyPrinted, .sortedKeys]).write(to: mapURL)
            savedPath = mapURL.path
        } catch {
            savedPath = "save failed: \(error.localizedDescription)"
        }
    }

    /// Appends to live.log. The log covers roughly the last day: once the current file is a day old
    /// (or past 5 MB) it becomes live.1.log, replacing the previous one, and a fresh file starts.
    private func appendLive(_ line: String) {
        let url = mapURL.deletingLastPathComponent().appendingPathComponent("live.log")
        logWrites += 1
        if logWrites == 1 || logWrites % 200 == 0 { rotateLogIfNeeded(url) }
        let data = (line + "\n").data(using: .utf8)!
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(data); try? h.close() }
        else { try? data.write(to: url) }
    }

    @ObservationIgnored private var logWrites = 0

    private func rotateLogIfNeeded(_ url: URL) {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: url.path) else { return }
        let age = Date().timeIntervalSince((attrs[.creationDate] as? Date) ?? Date())
        let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
        guard age > 24 * 3600 || size > 5_000_000 else { return }
        let old = url.deletingLastPathComponent().appendingPathComponent("live.1.log")
        try? fm.removeItem(at: old)
        try? fm.moveItem(at: url, to: old)
    }
}

extension Result {
    var isSuccess: Bool { if case .success = self { return true }; return false }
}
