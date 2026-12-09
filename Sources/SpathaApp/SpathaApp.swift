import AppKit
import SpathaCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            banners
            Picker("", selection: $model.page) {
                ForEach(Page.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
            .frame(width: 420)
            .padding(.top, 16)
            Group {
                switch model.page {
                case .buttons: buttonsPage
                case .dpi: DPIPage()
                case .lighting: LightingPage()
                }
            }
            .frame(width: 838, alignment: .topLeading)
            .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 18)
        }
    }

    private var buttonsPage: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                SideView()
                HStack(alignment: .top, spacing: 16) {
                    TopView()
                    VStack(alignment: .leading, spacing: 10) {
                        statusLine
                        Text("Click a button on the diagram, or press it on the mouse, to change what it does.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        if let a = model.lastAction {
                            Label(a, systemImage: "bolt.fill").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Diagnostics…") { openWindow(id: "diagnostics") }.controlSize(.small)
                    }
                    .frame(width: 170, height: 300, alignment: .topLeading)
                    .padding(.top, 20)
                }
            }
            VStack(spacing: 14) {
                ActionEditor()
                ButtonList()
            }
            .frame(width: 380)
        }
    }

    private var statusLine: some View {
        HStack(spacing: 6) {
            Circle().fill(model.connected && model.canListen ? Color.green : Color.orange).frame(width: 8, height: 8)
            Text(model.connected ? (model.canListen ? "Spatha X connected" : "Connected, can't read buttons")
                                 : "Mouse not found")
                .font(.callout.weight(.medium))
        }
    }

    @ViewBuilder private var banners: some View {
        if model.connected && !model.canListen {
            banner("spatha4mac needs Input Monitoring permission to see your button presses. Enable it, then quit and reopen spatha4mac.",
                   button: "Open Input Monitoring") { model.openInputMonitoring() }
        } else if model.inputBlocked {
            banner("Another app (likely Karabiner-Elements) is holding the mouse's keyboard interface. Quit it, then reconnect.",
                   button: "Reconnect") { model.connect() }
        }
        if model.connected && !model.unprogrammed.isEmpty {
            banner(model.unprogrammed.count == SpathaConfig.fkeyPlan.count
                   ? "The mouse's extra buttons aren't set up for spatha4mac yet. Setting up replaces what they do now (e.g. from Armoury Crate) and saves it to the mouse."
                   : "Some buttons aren't set up for spatha4mac (\(model.unprogrammed.joined(separator: ", "))). Setting up replaces what they do now and saves it to the mouse.",
                   button: model.settingUp ? "Setting up…" : "Set up buttons") { if !model.settingUp { model.setUpButtons() } }
        }
        if !model.canPost {
            banner("spatha4mac needs Accessibility permission to run shortcuts and commands.",
                   button: "Open Accessibility") { model.requestAccessibility() }
        }
    }

    private func banner(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(button, action: action)
        }
        .padding(.horizontal, 22).padding(.vertical, 10)
        .background(Color.orange.opacity(0.12))
    }
}

/// Launch options shared between the App and its delegate.
enum Launch {
    static let args = CommandLine.arguments
    static func arg(_ name: String) -> String? {
        args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    }
    /// Started by the login agent: stay in the menu bar, no window.
    static let background = args.contains("--background")
    static let showNotification = Notification.Name("org.nofriction.spatha4mac.show")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // one copy only: a second launch (Finder, login agent) hands over to the running one and exits
        let me = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0.processIdentifier != me }
        if Bundle.main.bundleIdentifier != nil, !others.isEmpty {
            if !Launch.background {
                DistributedNotificationCenter.default().postNotificationName(Launch.showNotification, object: nil,
                                                                             userInfo: nil, deliverImmediately: true)
            }
            exit(0)
        }
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DistributedNotificationCenter.default().addObserver(forName: Launch.showNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.model?.show("main") }
        }
        // drop the Dock icon again once the last window closes
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { note in
            let closing = note.object as? NSWindow
            DispatchQueue.main.async {
                let open = NSApp.windows.contains { $0 !== closing && $0.isVisible && $0.styleMask.contains(.titled) }
                if !open { NSApp.setActivationPolicy(.accessory) }
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { MainActor.assumeIsolated { model?.show("main") } }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

/// Menu bar icon. Its label view exists from launch, so it also wires up window opening.
struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(nsImage: SpathaArt.menuBarImage(filled: model.remapEnabled))
            .onAppear {
                model.openWindowAction = openWindow
                if !Launch.background { model.show("main") }
                if let snap = Launch.arg("--snapshot") { snapshot(snap) }
            }
    }

    private func snapshot(_ path: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if let v = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) })?.contentView?.superview,
               let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
            NSApp.terminate(nil)
        }
    }
}

struct MenuBarMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Text(model.connected ? (model.canListen ? "Spatha X connected" : "Spatha X: can't read buttons") : "Spatha X not found")
        if !model.canPost { Text("Needs Accessibility permission") }
        if let a = model.lastAction { Text("Last: \(a)") }
        Divider()
        Toggle("Buttons active", isOn: $model.remapEnabled)
        Toggle("Start at login", isOn: Binding(get: { model.startsAtLogin }, set: { model.setStartsAtLogin($0) }))
        Divider()
        Button("Open spatha4mac…") { model.show("main") }.keyboardShortcut(",")
        Button("Diagnostics…") { model.show("diagnostics") }
        Divider()
        Button("Quit spatha4mac") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

@main
struct SpathaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

    init() {
        if Bundle.main.bundleIdentifier == AppPaths.bundleID, AppPaths.migrateDefaults(keys: ["remapEnabled"]) {
            try? Login.service.register()      // the old Spatha app started at login; keep doing so
        }
        let support = AppPaths.support
        let map = Launch.arg("--map") ?? support.appendingPathComponent("button-map.json").path
        let m = AppModel(mapURL: URL(fileURLWithPath: map))
        if let sel = Launch.arg("--select") { m.select(sel) }
        if let t = Launch.arg("--type"), let type = ActionType(rawValue: t) { m.editorType = type }
        if let pg = Launch.arg("--page"), let page = Page.allCases.first(where: { $0.rawValue.lowercased().hasPrefix(pg.lowercased()) }) {
            m.page = page
        }
        _model = State(initialValue: m)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarMenu().environment(model)
                .onAppear { delegate.model = model }
        } label: {
            MenuBarLabel().environment(model)
                .onAppear { delegate.model = model }
        }

        Window("spatha4mac", id: "main") {
            ContentView().environment(model).fixedSize()
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window("spatha4mac Diagnostics", id: "diagnostics") {
            DiagnosticsView().environment(model).fixedSize()
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
