import AppKit
import SpathaCore
import SwiftUI

/// Separate window: button check wizard, interface status and raw events.
struct DiagnosticsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 14) {
                wizardHeader
                HStack(alignment: .top, spacing: 16) {
                    TopView().scaleEffect(0.8).frame(width: 164, height: 266)
                    SideView()
                }
                wizardControls
                Divider()
                VStack(alignment: .leading, spacing: 3) {
                    Text("Interfaces").font(.headline)
                    ForEach(model.interfaces, id: \.name) { i in
                        Text("\(i.name): \(i.resultText)").font(.caption.monospaced())
                            .foregroundStyle(i.ok ? Color.secondary : Color.orange)
                    }
                    Button("Reconnect") { model.connect() }.padding(.top, 4)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Raw events").font(.headline)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(model.log.prefix(120).enumerated()), id: \.offset) { _, line in
                            Text(line).font(.caption.monospaced()).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .frame(width: 280, height: 470)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
        }
        .padding(20)
    }

    @ViewBuilder private var wizardHeader: some View {
        if let c = model.current {
            VStack(alignment: .leading, spacing: 4) {
                Text("Button check · step \(model.step + 1) of \(physicalButtons.count)").font(.caption).foregroundStyle(.secondary)
                Text(c.prompt).font(.title3.weight(.semibold))
                Text("Nothing lights up? Press Space. Use the trackpad or keyboard for these controls.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Diagnostics").font(.title3.weight(.semibold))
                Text("Green = detected, orange = sends nothing. Press any button to see it light up.")
                    .font(.callout).foregroundStyle(.secondary)
                if let p = model.savedPath { Text("Saved: \(p)").font(.caption).textSelection(.enabled) }
            }
        }
    }

    private var wizardControls: some View {
        HStack {
            if model.wizardActive {
                Button("Skip (sends nothing)") { model.skip() }.keyboardShortcut(.space, modifiers: [])
                Button("Back") { model.back() }.disabled(model.step == 0)
                Button("Cancel") { model.cancelWizard() }
            } else {
                Button("Run button check") { model.startWizard() }
            }
        }
    }
}
