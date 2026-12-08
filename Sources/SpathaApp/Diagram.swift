import SpathaCore
import SwiftUI

/// Visual style of a diagram button, depending on mode.
struct ButtonStyleSpec {
    var fill: Color
    var stroke: Color
    var lineWidth: CGFloat
    var pulse = false
    var labelColor: Color = .primary
}

@MainActor
func spec(for id: String, model: AppModel) -> ButtonStyleSpec {
    if model.lit.contains(id) {
        return .init(fill: .accentColor, stroke: .accentColor, lineWidth: 2, labelColor: .white)
    }
    if model.wizardActive || model.current != nil {
        switch model.state(of: id) {
        case .target: return .init(fill: .accentColor.opacity(0.15), stroke: .accentColor, lineWidth: 3, pulse: true)
        case .mapped: return .init(fill: .green.opacity(0.25), stroke: .primary.opacity(0.35), lineWidth: 1)
        case .silent: return .init(fill: .orange.opacity(0.25), stroke: .primary.opacity(0.35), lineWidth: 1)
        default: return .init(fill: .primary.opacity(0.05), stroke: .primary.opacity(0.35), lineWidth: 1)
        }
    }
    guard remappable.contains(id) else {
        return .init(fill: .primary.opacity(0.04), stroke: .primary.opacity(0.2), lineWidth: 1, labelColor: .secondary)
    }
    let assigned = model.action(for: id) != .none
    let selected = model.selected == id
    return .init(fill: assigned ? .accentColor.opacity(selected ? 0.32 : 0.16) : .primary.opacity(0.05),
                 stroke: selected ? .accentColor : .primary.opacity(0.4),
                 lineWidth: selected ? 2.5 : 1)
}

/// A button drawn as any shape laid out in its parent's coordinate space.
struct ButtonView<S: Shape>: View {
    @Environment(AppModel.self) private var model
    let id: String
    let label: String
    let shape: S
    let labelAt: CGPoint

    @State private var pulse = false

    var body: some View {
        let s = spec(for: id, model: model)
        ZStack {
            shape.fill(s.fill)
            shape.stroke(s.stroke, lineWidth: s.lineWidth).opacity(s.pulse && pulse ? 0.3 : 1)
            Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(s.labelColor).position(labelAt)
        }
        .contentShape(shape)
        .onTapGesture { model.select(id) }
        .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true } }
        .animation(.easeOut(duration: 0.12), value: model.lit)
        .help(remappable.contains(id) ? "\(physical(id).name): \(model.action(for: id).display)" : physical(id).name)
    }
}

struct Polygon: Shape {
    let points: [CGPoint]
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addLines(points)
        p.closeSubpath()
        return p
    }
    var centroid: CGPoint {
        CGPoint(x: points.map(\.x).reduce(0, +) / CGFloat(points.count),
                y: points.map(\.y).reduce(0, +) / CGFloat(points.count))
    }
}

/// Rounded rect centred at `c` in the parent's coordinate space.
struct Box: Shape {
    let c: CGPoint, w: CGFloat, h: CGFloat, r: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(roundedRect: CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h), cornerRadius: r)
    }
}

@MainActor
func boxButton(_ id: String, _ label: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 6) -> some View {
    ButtonView(id: id, label: label, shape: Box(c: CGPoint(x: x, y: y), w: w, h: h, r: r), labelAt: CGPoint(x: x, y: y))
}

/// Top view, front of the mouse at the top. Based on ASUS product photos.
struct TopView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 90).fill(Color.primary.opacity(0.05))
                .overlay(RoundedRectangle(cornerRadius: 90).stroke(Color.primary.opacity(0.25)))
                .frame(width: 200, height: 316).position(x: 105, y: 162)
            boxButton("left", "", 63, 85, 60, 140, r: 26)
            boxButton("right", "", 153, 85, 70, 140, r: 26)
            boxButton("top1", "▲", 20, 58, 16, 34, r: 4)
            boxButton("top2", "▼", 20, 98, 16, 34, r: 4)
            boxButton("wheelUp", "", 108, 28, 24, 18, r: 4)
            boxButton("middle", "", 108, 60, 24, 40)
            boxButton("wheelDown", "", 108, 92, 24, 18, r: 4)
            boxButton("dpi", "DPI", 108, 124, 34, 20, r: 5)
            Text("TOP").font(.caption2.weight(.medium)).foregroundStyle(.tertiary).position(x: 105, y: 250)
        }
        .frame(width: 210, height: 326)
    }
}

/// Left side: the six thumb buttons form the "ROG eye", 3 rows x 2 (front, back). Front is on the left.
struct SideView: View {
    static let L = CGPoint(x: 48, y: 136), TL = CGPoint(x: 176, y: 38), T = CGPoint(x: 208, y: 32)
    static let TR = CGPoint(x: 362, y: 68), R1 = CGPoint(x: 348, y: 100), R2 = CGPoint(x: 316, y: 158)
    static let BR = CGPoint(x: 276, y: 202), P = CGPoint(x: 172, y: 207)
    static let C = CGPoint(x: 256, y: 102), M = CGPoint(x: 212, y: 148)
    static let polys: [(String, Polygon)] = [
        ("side1", Polygon(points: [L, TL, T, C])),
        ("side2", Polygon(points: [T, TR, R1, C])),
        ("side3", Polygon(points: [L, C, M])),
        ("side4", Polygon(points: [C, R1, R2, M])),
        ("side5", Polygon(points: [L, M, P])),
        ("side6", Polygon(points: [M, R2, BR, P])),
    ]

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 60).fill(Color.primary.opacity(0.05))
                .overlay(RoundedRectangle(cornerRadius: 60).stroke(Color.primary.opacity(0.25)))
                .frame(width: 390, height: 210).position(x: 205, y: 120)
            ForEach(Self.polys, id: \.0) { id, poly in
                ButtonView(id: id, label: String(id.last!), shape: poly, labelAt: poly.centroid)
            }
            Text("← FRONT          THUMB SIDE").font(.caption2.weight(.medium)).foregroundStyle(.tertiary)
                .position(x: 200, y: 232)
        }
        .frame(width: 410, height: 244)
    }
}
