import AppKit
import SpathaCore
import SwiftUI

// MARK: - Shared

/// Status / error footer for pages that write to the mouse.
struct ConfigFooter: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 8) {
            if let e = model.configError {
                Label(e, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            } else if let s = model.configStatus {
                Label(s, systemImage: s.hasPrefix("Saved") ? "checkmark.circle.fill" : "arrow.triangle.2.circlepath")
                    .foregroundStyle(s.hasPrefix("Saved") ? Color.green : Color.secondary)
            } else {
                Text("Changes apply instantly and are stored on the mouse.").foregroundStyle(.secondary)
            }
            Spacer()
            Button("Reload from mouse") { model.loadConfig() }.controlSize(.small)
        }
        .font(.callout)
    }
}

struct Unavailable: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "computermouse").font(.system(size: 34)).foregroundStyle(.tertiary)
            Text(model.configError ?? "Reading the mouse…").foregroundStyle(.secondary)
            Button("Try again") { model.loadConfig() }
        }
        .frame(maxWidth: .infinity, minHeight: 420)
    }
}

// MARK: - DPI & performance

struct DPIPage: View {
    @Environment(AppModel.self) private var model
    static let tint: [Color] = [.blue, .green, .orange, .pink]

    var body: some View {
        if let s = model.settings {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 18) {
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("DPI stages").font(.title3.weight(.semibold))
                                Text("The DPI button just below the wheel cycles 1 → 2 → 3 → 4 → 1.")
                                    .font(.callout).foregroundStyle(.secondary)
                            }
                            cycleStrip(s.dpi)
                            ForEach(0..<4, id: \.self) { i in stageRow(i, s.dpi[i]) }
                        }
                    }
                    .frame(width: 500)

                    Card {
                        VStack(alignment: .leading, spacing: 18) {
                            Text("Performance").font(.title3.weight(.semibold))
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Polling rate").font(.headline)
                                Picker("", selection: Binding(get: { s.pollingHz }, set: { model.setPolling($0) })) {
                                    ForEach(SpathaConfig.pollingRates, id: \.self) { Text("\($0) Hz").tag($0) }
                                }
                                .pickerStyle(.segmented).labelsHidden()
                                Text("How often the mouse reports. 1000 Hz is smoothest; lower saves battery.")
                                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Button response").font(.headline)
                                Picker("", selection: Binding(get: { s.debounceMs }, set: { model.setDebounce($0) })) {
                                    ForEach(SpathaConfig.debounceTimes, id: \.self) { Text("\($0) ms").tag($0) }
                                }
                                .labelsHidden().frame(width: 110)
                                Text("Debounce time. Raise it if clicks ever register twice.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                Toggle("Angle snapping", isOn: Binding(get: { s.angleSnapping }, set: { model.setSnapping($0) }))
                                    .font(.headline).toggleStyle(.switch)
                                Text("Straightens slightly wobbly horizontal and vertical movements.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                ConfigFooter()
            }
        } else {
            Unavailable()
        }
    }

    /// The four stages on a shared log scale, showing the cycle order.
    private func cycleStrip(_ dpi: [Int]) -> some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.07)).frame(height: 6).position(x: w / 2, y: 16)
                ForEach(0..<4, id: \.self) { i in
                    let x = CGFloat(Self.logPos(dpi[i])) * (w - 24) + 12
                    VStack(spacing: 2) {
                        Circle().fill(Self.tint[i]).frame(width: 14, height: 14)
                            .overlay(Text("\(i + 1)").font(.system(size: 8, weight: .bold)).foregroundStyle(.white))
                        Text("\(dpi[i])").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .position(x: x, y: 22)
                }
            }
        }
        .frame(height: 40)
    }

    private func stageRow(_ i: Int, _ dpi: Int) -> some View {
        HStack(spacing: 12) {
            Text("\(i + 1)").font(.callout.weight(.bold)).foregroundStyle(.white)
                .frame(width: 24, height: 24).background(Circle().fill(Self.tint[i]))
            Slider(value: Binding(get: { Self.logPos(dpi) },
                                  set: { model.previewDPI(stage: i, Self.dpi(atLog: $0)) }),
                   in: 0...1) { editing in
                if !editing { model.setDPI(stage: i, model.settings?.dpi[i] ?? dpi) }
            }
            .tint(Self.tint[i])
            DPIField(value: dpi) { model.setDPI(stage: i, $0) }
            Stepper("", onIncrement: { model.setDPI(stage: i, dpi + 50) },
                    onDecrement: { model.setDPI(stage: i, dpi - 50) }).labelsHidden()
        }
    }

    // log scale so 400–3200 gets most of the slider
    static let lo = log(Double(SpathaConfig.dpiRange.lowerBound)), hi = log(Double(SpathaConfig.dpiRange.upperBound))
    static func logPos(_ dpi: Int) -> Double { (log(Double(max(dpi, 100))) - lo) / (hi - lo) }
    static func dpi(atLog p: Double) -> Int { Int(exp(lo + p * (hi - lo)).rounded()) }
}

/// Number field that commits on Return / focus loss.
struct DPIField: View {
    let value: Int
    let commit: (Int) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $text)
            .textFieldStyle(.roundedBorder)
            .font(.body.monospacedDigit())
            .multilineTextAlignment(.trailing)
            .frame(width: 70)
            .focused($focused)
            .onAppear { text = "\(value)" }
            .onChange(of: value) { if !focused { text = "\(value)" } }
            .onSubmit { done() }
            .onChange(of: focused) { if !focused { done() } }
    }

    private func done() {
        if let v = Int(text.filter(\.isNumber)), v != value { commit(v) } else { text = "\(value)" }
    }
}

// MARK: - Lighting

struct LightingPage: View {
    @Environment(AppModel.self) private var model
    static let swatches: [(Int, Int, Int)] = [
        (255, 0, 0), (255, 90, 0), (255, 210, 0), (0, 255, 0), (0, 255, 200),
        (0, 120, 255), (0, 0, 255), (140, 0, 255), (255, 0, 160), (255, 255, 255),
    ]

    var body: some View {
        if let led = model.currentLED {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 18) {
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Lights").font(.title3.weight(.semibold)).padding(.bottom, 4)
                            ForEach(LEDZone.allCases) { z in zoneRow(z) }
                        }
                    }
                    .frame(width: 260)

                    Card {
                        VStack(alignment: .leading, spacing: 18) {
                            Text(model.ledZone.title).font(.title3.weight(.semibold))
                            modeGrid(led)
                            if LEDMode(rawValue: led.mode)?.usesColor ?? false { colorRow(led) }
                            if led.mode == LEDMode.rainbow.rawValue { directionRow(led) }
                            brightnessRow(led)
                        }
                    }
                }
                ConfigFooter()
            }
        } else {
            Unavailable()
        }
    }

    private func zoneRow(_ z: LEDZone) -> some View {
        let on = model.ledZone == z
        let state = model.leds[z == .all ? .logo : z]
        return Button { model.selectZone(z) } label: {
            HStack(spacing: 10) {
                swatch(state).frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(z.title).font(.body.weight(on ? .semibold : .regular))
                    Text(z == .all ? "Logo, wheel and thumb buttons" : (state.flatMap { LEDMode(rawValue: $0.mode)?.title } ?? "—"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? Color.accentColor.opacity(0.14) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func swatch(_ s: LEDState?) -> some View {
        if let s, s.mode == LEDMode.rainbow.rawValue || s.mode == LEDMode.colorCycle.rawValue {
            Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
        } else if let s {
            Circle().fill(Color(red: Double(s.r) / 255, green: Double(s.g) / 255, blue: Double(s.b) / 255))
                .overlay(Circle().stroke(Color.primary.opacity(0.2)))
        } else {
            Circle().fill(Color.primary.opacity(0.1))
        }
    }

    private func modeGrid(_ led: LEDState) -> some View {
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(LEDMode.allCases) { m in
                    let on = led.mode == m.rawValue
                    Button { model.setLED { $0.mode = m.rawValue } } label: {
                        VStack(spacing: 5) {
                            Image(systemName: m.symbol).font(.system(size: 17))
                            Text(m.title).font(.callout)
                        }
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .background(RoundedRectangle(cornerRadius: 8).fill(on ? Color.accentColor : Color.primary.opacity(0.05)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if model.ledZone != .all {
                Text("Rainbow runs across the whole mouse, so picking it switches to All lights.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func colorRow(_ led: LEDState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Colour").font(.headline)
            HStack(spacing: 7) {
                ForEach(Array(Self.swatches.enumerated()), id: \.offset) { _, c in
                    let on = led.r == c.0 && led.g == c.1 && led.b == c.2
                    Button { model.setLED { $0.r = c.0; $0.g = c.1; $0.b = c.2 } } label: {
                        Circle().fill(Color(red: Double(c.0) / 255, green: Double(c.1) / 255, blue: Double(c.2) / 255))
                            .frame(width: 24, height: 24)
                            .overlay(Circle().stroke(on ? Color.primary : Color.primary.opacity(0.2), lineWidth: on ? 2.5 : 1))
                    }
                    .buttonStyle(.plain)
                }
                Divider().frame(height: 22)
                ColorPicker("", selection: Binding(
                    get: { Color(red: Double(led.r) / 255, green: Double(led.g) / 255, blue: Double(led.b) / 255) },
                    set: { c in
                        let ns = NSColor(c).usingColorSpace(.sRGB) ?? .white
                        model.setLED {
                            $0.r = Int((ns.redComponent * 255).rounded())
                            $0.g = Int((ns.greenComponent * 255).rounded())
                            $0.b = Int((ns.blueComponent * 255).rounded())
                        }
                    }), supportsOpacity: false)
                    .labelsHidden()
                    .help("Custom colour")
            }
        }
    }

    private func directionRow(_ led: LEDState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Direction").font(.headline)
            Picker("", selection: Binding(get: { led.direction }, set: { d in model.setLED { $0.direction = d } })) {
                Image(systemName: "arrow.left").tag(0)
                Image(systemName: "arrow.right").tag(1)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 120)
        }
    }

    private func brightnessRow(_ led: LEDState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Brightness").font(.headline)
                Spacer()
                Text(led.brightness == 0 ? "Off" : "\(led.brightness)%").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Image(systemName: "sun.min").foregroundStyle(.secondary)
                Slider(value: Binding(get: { Double(led.brightness) },
                                      set: { v in model.setLED { $0.brightness = Int((v / 5).rounded()) * 5 } }), in: 0...100)
                Image(systemName: "sun.max").foregroundStyle(.secondary)
            }
        }
    }
}
