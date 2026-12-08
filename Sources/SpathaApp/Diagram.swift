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

/// Top view, front of the mouse at the top. The body outline is traced from the alpha mask of
/// ASUS's top-down product photo (scale 0.5); buttons follow the seams in the same photo.
struct TopView: View {
    static func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    static let body = Polygon(points: [p(161.0, 4.0), p(120.5, 8.5), p(87.0, 13.0), p(63.0, 17.5), p(42.0, 22.0), p(38.0, 26.5), p(33.5, 31.0), p(29.0, 35.5), p(26.5, 40.0), p(26.0, 44.5), p(25.5, 49.0), p(24.5, 53.5), p(24.0, 58.0), p(23.0, 62.5), p(22.0, 67.0), p(21.5, 71.5), p(20.5, 76.0), p(20.0, 80.5), p(19.0, 85.0), p(18.5, 89.5), p(19.0, 94.0), p(20.5, 98.5), p(22.0, 103.0), p(22.5, 107.5), p(21.5, 112.0), p(21.0, 116.5), p(20.5, 121.0), p(21.5, 125.5), p(20.0, 130.0), p(17.0, 134.5), p(13.5, 139.0), p(10.0, 143.5), p(6.5, 148.0), p(4.0, 152.5), p(3.5, 157.0), p(4.0, 161.5), p(4.0, 166.0), p(4.5, 170.5), p(4.5, 175.0), p(5.0, 179.5), p(5.5, 184.0), p(5.5, 188.5), p(6.0, 193.0), p(6.5, 197.5), p(6.5, 202.0), p(7.0, 206.5), p(7.5, 211.0), p(7.5, 215.5), p(8.0, 220.0), p(9.5, 224.5), p(13.5, 229.0), p(17.5, 233.5), p(21.0, 238.0), p(25.0, 242.5), p(29.0, 247.0), p(33.0, 251.5), p(37.0, 256.0), p(41.0, 260.5), p(43.5, 265.0), p(45.5, 269.5), p(48.0, 274.0), p(50.5, 278.5), p(53.0, 283.0), p(55.5, 287.5), p(58.5, 292.0), p(61.5, 296.5), p(65.0, 301.0), p(69.5, 305.5), p(85.5, 309.5), p(98.0, 309.5), p(134.0, 305.5), p(145.5, 301.0), p(151.5, 296.5), p(156.0, 292.0), p(160.0, 287.5), p(163.5, 283.0), p(166.5, 278.5), p(169.5, 274.0), p(172.0, 269.5), p(174.5, 265.0), p(176.5, 260.5), p(178.5, 256.0), p(180.5, 251.5), p(182.0, 247.0), p(183.5, 242.5), p(184.5, 238.0), p(186.0, 233.5), p(187.0, 229.0), p(187.5, 224.5), p(188.5, 220.0), p(189.5, 215.5), p(190.5, 211.0), p(191.0, 206.5), p(192.0, 202.0), p(192.5, 197.5), p(193.5, 193.0), p(194.0, 188.5), p(194.5, 184.0), p(195.5, 179.5), p(196.0, 175.0), p(196.5, 170.5), p(197.0, 166.0), p(197.5, 161.5), p(198.0, 157.0), p(198.5, 152.5), p(198.5, 148.0), p(199.0, 143.5), p(199.0, 139.0), p(199.0, 134.5), p(199.0, 130.0), p(199.0, 125.5), p(199.0, 121.0), p(198.5, 116.5), p(198.5, 112.0), p(198.5, 107.5), p(198.0, 103.0), p(195.0, 98.5), p(190.5, 94.0), p(186.0, 89.5), p(181.5, 85.0), p(177.0, 80.5), p(173.0, 76.0), p(174.0, 71.5), p(175.0, 67.0), p(176.0, 62.5), p(177.0, 58.0), p(178.0, 53.5), p(179.0, 49.0), p(179.5, 44.5), p(179.0, 40.0), p(178.5, 35.5), p(178.5, 31.0), p(178.0, 26.5), p(177.0, 22.0), p(175.5, 17.5), p(174.0, 13.0), p(172.5, 8.5), p(170.5, 4.0)])
    static let leftButton = Polygon(points: [p(55, 21), p(96, 11), p(96, 123), p(50, 154), p(55, 110), p(54, 66)])
    static let rightButton = Polygon(points: [p(121, 9), p(168, 4), p(176, 62), p(171, 136), p(121, 124)])
    static let small1 = Polygon(points: [p(41, 27), p(53, 23), p(54, 62), p(42, 66)])
    static let small2 = Polygon(points: [p(42, 69), p(54, 65), p(55, 108), p(43, 112)])
    static let thumbRest = Polygon(points: [p(20, 131), p(50, 156), p(53, 250), p(32, 252), p(6, 162)])

    var body: some View {
        ZStack {
            Self.body.fill(Color.primary.opacity(0.05))
            Self.body.stroke(Color.primary.opacity(0.28), lineWidth: 1)
            // non-button detail: wheel slot, thumb rest, right-side panel seam, ROG logo
            Box(c: Self.p(109, 66), w: 26, h: 116, r: 7).fill(Color.primary.opacity(0.06))
            Self.thumbRest.fill(Color.primary.opacity(0.04))
            Self.thumbRest.stroke(Color.primary.opacity(0.15), lineWidth: 1)
            Path { p in p.move(to: Self.p(171, 136)); p.addLine(to: Self.p(184, 218)) }
                .stroke(Color.primary.opacity(0.15), lineWidth: 1)
            Text("ROG").font(.system(size: 9, weight: .heavy)).foregroundStyle(.tertiary).position(x: 106, y: 278)

            ButtonView(id: "left", label: "", shape: Self.leftButton, labelAt: Self.leftButton.centroid)
            ButtonView(id: "right", label: "", shape: Self.rightButton, labelAt: Self.rightButton.centroid)
            ButtonView(id: "top1", label: "▲", shape: Self.small1, labelAt: Self.small1.centroid)
            ButtonView(id: "top2", label: "▼", shape: Self.small2, labelAt: Self.small2.centroid)
            boxButton("wheelUp", "", 109, 54, 14, 11, r: 3)
            boxButton("middle", "", 109, 75, 14, 26, r: 4)
            boxButton("wheelDown", "", 109, 96, 14, 11, r: 3)
            boxButton("dpi", "DPI", 109, 115, 24, 13, r: 4)
            Text("TOP").font(.caption2.weight(.medium)).foregroundStyle(.tertiary).position(x: 106, y: 322)
        }
        .frame(width: 205, height: 332)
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
