import AppKit
import SpathaCore
import SwiftUI
import UniformTypeIdentifiers

/// Card container used for the right-hand panels.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08)))
    }
}

/// Editor for the selected button's action.
struct ActionEditor: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let b = physical(model.selected)
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.name).font(.title3.weight(.semibold))
                        Text(b.location).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("sends \(model.selectedKey)").font(.caption.monospaced()).foregroundStyle(.tertiary)
                }

                Picker("", selection: Binding(get: { model.editorType }, set: { model.setType($0) })) {
                    ForEach(ActionType.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Group {
                    switch model.editorType {
                    case .shortcut: ShortcutRecorder()
                    case .system: SystemPicker()
                    case .mouse: MousePicker()
                    case .app: AppPicker()
                    case .shell: ShellEditor()
                    case .none:
                        Text("This button does nothing.").foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 60)
                    }
                }
                .frame(minHeight: 60, alignment: .top)
            }
        }
    }
}

struct ShortcutRecorder: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let recording = model.recordingKey != nil
        let action = model.selectedAction
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    recording ? model.stopRecording() : model.startRecording()
                } label: {
                    Group {
                        if recording {
                            let g = KeyCodes.glyphs(model.liveFlags)
                            Text(g.isEmpty ? "Type a shortcut…" : g + "…").foregroundStyle(Color.accentColor)
                        } else if case .keys = action {
                            Text(action.display).font(.system(size: 20, weight: .medium, design: .rounded))
                        } else {
                            Text("Click to record").foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8)
                    .stroke(recording ? Color.accentColor : Color.primary.opacity(0.15), lineWidth: recording ? 2 : 1))

                if case .keys = action, !recording {
                    Button { model.setAction(.none); model.editorType = .shortcut } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear")
                }
            }
            Text(recording ? "Press the keys now. Esc cancels."
                           : "Click, then press the shortcut. System shortcuts like ⌘Tab work too.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

func cgFlags(_ m: NSEvent.ModifierFlags) -> CGEventFlags {
    var f: CGEventFlags = []
    if m.contains(.command) { f.insert(.maskCommand) }
    if m.contains(.option) { f.insert(.maskAlternate) }
    if m.contains(.control) { f.insert(.maskControl) }
    if m.contains(.shift) { f.insert(.maskShift) }
    return f
}

struct SystemPicker: View {
    @Environment(AppModel.self) private var model
    private let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(SystemCommand.groups, id: \.0) { title, cmds in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(cmds) { c in tile(c) }
                        }
                    }
                }
            }
        }
        .frame(height: 230)
    }

    private func tile(_ c: SystemCommand) -> some View {
        let on = model.selectedAction == .system(c)
        return Button { model.setAction(.system(c)) } label: {
            HStack(spacing: 7) {
                Image(systemName: c.symbol).frame(width: 18)
                Text(c.title).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .font(.callout)
            .padding(.horizontal, 8).frame(height: 30)
            .foregroundStyle(on ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color.accentColor : Color.primary.opacity(0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct MousePicker: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                tile(.mouse(3), "Back", "chevron.left")
                tile(.mouse(4), "Forward", "chevron.right")
                tile(.mouse(2), "Middle click", "circle.circle")
            }
            HStack(spacing: 6) {
                tile(.sideScroll, "Side-scroll", "arrow.left.and.right")
                tile(.gesture, "Gestures", "hand.draw")
            }
            Text(caption).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var caption: String {
        switch model.selectedAction {
        case .sideScroll: return "Hold this button and the scroll wheel scrolls sideways."
        case .gesture: return "Hold this button and swipe the mouse once: ← → switch desktops, ↑ Mission Control, ↓ app windows."
        default: return "Side-scroll and Gestures work while the button is held."
        }
    }

    private func tile(_ action: ButtonAction, _ title: String, _ symbol: String) -> some View {
        let on = model.selectedAction == action
        return Button { model.setAction(action) } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 15))
                Text(title).font(.caption)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .foregroundStyle(on ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? Color.accentColor : Color.primary.opacity(0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct AppPicker: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 10) {
            if case .openApp(let path) = model.selectedAction {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 36, height: 36)
                Text(model.selectedAction.display).font(.body.weight(.medium))
            } else {
                Text("No app chosen").foregroundStyle(.secondary)
            }
            Spacer()
            Button("Choose app…") { choose() }
        }
        .frame(minHeight: 44)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { model.setAction(.openApp(url.path)) }
    }
}

struct ShellEditor: View {
    @Environment(AppModel.self) private var model
    @State private var text = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("e.g. open ~/Downloads", text: $text)
                    .textFieldStyle(.roundedBorder).font(.body.monospaced())
                    .onSubmit { model.setAction(.shell(text)) }
                Button("Save") { model.setAction(.shell(text)) }
                    .disabled(text == { if case .shell(let s) = model.selectedAction { return s }; return "" }())
            }
            Text("Runs with zsh when you press the button.").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { if case .shell(let s) = model.selectedAction { text = s } }
        .onChange(of: model.selected) { if case .shell(let s) = model.selectedAction { text = s } else { text = "" } }
    }
}

/// Compact list of all remappable buttons and what they do.
struct ButtonList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Card {
            VStack(spacing: 2) {
                ForEach(remappable, id: \.self) { pid in
                    let a = model.action(for: pid)
                    let on = model.selected == pid
                    Button { model.select(pid) } label: {
                        HStack(spacing: 10) {
                            Text(pid.hasPrefix("side") ? String(pid.last!) : (pid == "top1" ? "▲" : "▼"))
                                .font(.caption.weight(.bold)).frame(width: 20, height: 20)
                                .background(Circle().fill(on ? Color.accentColor : Color.primary.opacity(0.1)))
                                .foregroundStyle(on ? Color.white : Color.primary)
                            Text(physical(pid).name).frame(width: 90, alignment: .leading)
                            Image(systemName: a.symbol).foregroundStyle(.secondary).frame(width: 16)
                            Text(a.display).lineLimit(1).foregroundStyle(a == .none ? .tertiary : .primary)
                            Spacer()
                        }
                        .font(.callout)
                        .padding(.horizontal, 6).frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color.accentColor.opacity(0.12) : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
