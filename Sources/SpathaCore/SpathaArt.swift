import AppKit

/// Artwork drawn from the Spatha X's real top-view outline (traced from ASUS's top-down product photo,
/// diagram units with the front at the top): the app icon and the menu bar icon.
public enum SpathaArt {
    private static func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// Body outline, diagram units (y down). Also used by the app's top-view diagram.
    public static let outline: [CGPoint] = [p(161.0, 4.0), p(120.5, 8.5), p(87.0, 13.0), p(63.0, 17.5), p(42.0, 22.0), p(38.0, 26.5), p(33.5, 31.0), p(29.0, 35.5), p(26.5, 40.0), p(26.0, 44.5), p(25.5, 49.0), p(24.5, 53.5), p(24.0, 58.0), p(23.0, 62.5), p(22.0, 67.0), p(21.5, 71.5), p(20.5, 76.0), p(20.0, 80.5), p(19.0, 85.0), p(18.5, 89.5), p(19.0, 94.0), p(20.5, 98.5), p(22.0, 103.0), p(22.5, 107.5), p(21.5, 112.0), p(21.0, 116.5), p(20.5, 121.0), p(21.5, 125.5), p(20.0, 130.0), p(17.0, 134.5), p(13.5, 139.0), p(10.0, 143.5), p(6.5, 148.0), p(4.0, 152.5), p(3.5, 157.0), p(4.0, 161.5), p(4.0, 166.0), p(4.5, 170.5), p(4.5, 175.0), p(5.0, 179.5), p(5.5, 184.0), p(5.5, 188.5), p(6.0, 193.0), p(6.5, 197.5), p(6.5, 202.0), p(7.0, 206.5), p(7.5, 211.0), p(7.5, 215.5), p(8.0, 220.0), p(9.5, 224.5), p(13.5, 229.0), p(17.5, 233.5), p(21.0, 238.0), p(25.0, 242.5), p(29.0, 247.0), p(33.0, 251.5), p(37.0, 256.0), p(41.0, 260.5), p(43.5, 265.0), p(45.5, 269.5), p(48.0, 274.0), p(50.5, 278.5), p(53.0, 283.0), p(55.5, 287.5), p(58.5, 292.0), p(61.5, 296.5), p(65.0, 301.0), p(69.5, 305.5), p(85.5, 309.5), p(98.0, 309.5), p(134.0, 305.5), p(145.5, 301.0), p(151.5, 296.5), p(156.0, 292.0), p(160.0, 287.5), p(163.5, 283.0), p(166.5, 278.5), p(169.5, 274.0), p(172.0, 269.5), p(174.5, 265.0), p(176.5, 260.5), p(178.5, 256.0), p(180.5, 251.5), p(182.0, 247.0), p(183.5, 242.5), p(184.5, 238.0), p(186.0, 233.5), p(187.0, 229.0), p(187.5, 224.5), p(188.5, 220.0), p(189.5, 215.5), p(190.5, 211.0), p(191.0, 206.5), p(192.0, 202.0), p(192.5, 197.5), p(193.5, 193.0), p(194.0, 188.5), p(194.5, 184.0), p(195.5, 179.5), p(196.0, 175.0), p(196.5, 170.5), p(197.0, 166.0), p(197.5, 161.5), p(198.0, 157.0), p(198.5, 152.5), p(198.5, 148.0), p(199.0, 143.5), p(199.0, 139.0), p(199.0, 134.5), p(199.0, 130.0), p(199.0, 125.5), p(199.0, 121.0), p(198.5, 116.5), p(198.5, 112.0), p(198.5, 107.5), p(198.0, 103.0), p(195.0, 98.5), p(190.5, 94.0), p(186.0, 89.5), p(181.5, 85.0), p(177.0, 80.5), p(173.0, 76.0), p(174.0, 71.5), p(175.0, 67.0), p(176.0, 62.5), p(177.0, 58.0), p(178.0, 53.5), p(179.0, 49.0), p(179.5, 44.5), p(179.0, 40.0), p(178.5, 35.5), p(178.5, 31.0), p(178.0, 26.5), p(177.0, 22.0), p(175.5, 17.5), p(174.0, 13.0), p(172.5, 8.5), p(170.5, 4.0)]

    // seams and details, diagram units
    static let leftSeam = [p(96, 9), p(96, 123), p(50, 154)]
    static let rightSeam = [p(121, 7), p(121, 124), p(171, 136), p(184, 218)]
    static let smallSeam = [p(55, 21), p(54, 66), p(55, 110), p(50, 154)]
    static let thumbRest = [p(20, 131), p(50, 156), p(53, 250), p(32, 252), p(6, 162)]
    static let wheelSlot = CGRect(x: 96, y: 8, width: 26, height: 116)
    static let wheel = CGRect(x: 102, y: 44, width: 14, height: 54)
    static let dpi = CGRect(x: 100, y: 108.5, width: 18, height: 12)

    static let bounds: CGRect = {
        let xs = outline.map(\.x), ys = outline.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }()

    /// Maps diagram units into `rect` (aspect fit, centred), flipping to Core Graphics' y-up space.
    static func fit(_ rect: CGRect) -> CGAffineTransform {
        let s = min(rect.width / bounds.width, rect.height / bounds.height)
        return CGAffineTransform(a: s, b: 0, c: 0, d: -s, tx: rect.midX - bounds.midX * s, ty: rect.midY + bounds.midY * s)
    }

    /// The outline lightly smoothed (it was traced from pixels) and joined with Catmull-Rom curves.
    public static func outlinePath(_ t: CGAffineTransform = .identity) -> CGPath {
        let n = outline.count
        let sm: [CGPoint] = (0..<n).map { i in
            let w = (-2...2).map { outline[(i + $0 + n) % n] }
            return CGPoint(x: w.map(\.x).reduce(0, +) / 5, y: w.map(\.y).reduce(0, +) / 5)
        }
        let path = CGMutablePath()
        path.move(to: sm[0], transform: t)
        for i in 0..<n {
            let p0 = sm[(i - 1 + n) % n], p1 = sm[i], p2 = sm[(i + 1) % n], p3 = sm[(i + 2) % n]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2, transform: t)
        }
        path.closeSubpath()
        return path
    }

    static func polyline(_ pts: [CGPoint], _ t: CGAffineTransform, closed: Bool = false) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: pts, transform: t)
        if closed { path.closeSubpath() }
        return path
    }

    static func pill(_ r: CGRect, _ t: CGAffineTransform) -> CGPath {
        let rr = r.applying(t).standardized
        let rad = min(rr.width, rr.height) / 2
        return CGPath(roundedRect: rr, cornerWidth: rad, cornerHeight: rad, transform: nil)
    }

    // MARK: app icon

    /// The app icon as a 1024×1024 PNG: a light Spatha X on a dark macOS tile with a red wheel.
    public static func appIconPNG() -> Data? {
        let S = 1024
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let cg = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        func c(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
            CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
        }
        func gradient(_ colors: [CGColor]) -> CGGradient { CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: nil)! }
        func clipped(_ path: CGPath, _ draw: () -> Void) { cg.saveGState(); cg.addPath(path); cg.clip(); draw(); cg.restoreGState() }

        // macOS tile: 824pt at (100,100) with a soft shadow
        let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: c(0x000000, 0.35))
        cg.addPath(tile); cg.setFillColor(c(0x1b1d22)); cg.fillPath()
        cg.restoreGState()
        clipped(tile) {
            cg.drawLinearGradient(gradient([c(0x2f323a), c(0x121317)]), start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
            cg.drawRadialGradient(gradient([c(0xff2a3c, 0.30), c(0xff2a3c, 0)]), startCenter: CGPoint(x: 512, y: 210), startRadius: 0,
                                  endCenter: CGPoint(x: 512, y: 210), endRadius: 440, options: [])
        }

        // the mouse
        let t = fit(CGRect(x: 212, y: 186, width: 600, height: 652))
        let s = t.a
        let body = outlinePath(t)
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: c(0x000000, 0.55))
        cg.addPath(body); cg.setFillColor(c(0xf4f5f8)); cg.fillPath()
        cg.restoreGState()
        let bb = body.boundingBox
        clipped(body) {
            cg.drawLinearGradient(gradient([c(0xffffff), c(0xd9dce3)]), start: CGPoint(x: bb.midX, y: bb.maxY), end: CGPoint(x: bb.midX, y: bb.minY), options: [])
            cg.addPath(polyline(thumbRest, t, closed: true)); cg.setFillColor(c(0x1b1d22, 0.08)); cg.fillPath()
            cg.setStrokeColor(c(0x1b1d22, 0.85)); cg.setLineCap(.round); cg.setLineJoin(.round)
            cg.setLineWidth(2.6 * s)
            for seam in [leftSeam, rightSeam, smallSeam] { cg.addPath(polyline(seam, t)) }
            cg.strokePath()
            cg.addPath(pill(wheelSlot, t)); cg.setFillColor(c(0x1b1d22)); cg.fillPath()
            cg.addPath(pill(dpi, t)); cg.setFillColor(c(0x3a3d45)); cg.fillPath()
        }
        // glowing red wheel
        cg.saveGState()
        cg.setShadow(offset: .zero, blur: 26, color: c(0xff2a3c, 0.9))
        cg.addPath(pill(wheel, t)); cg.setFillColor(c(0xff3346)); cg.fillPath()
        cg.restoreGState()

        guard let img = cg.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])
    }

    // MARK: menu bar

    /// Template image for the menu bar: filled when buttons are active, outlined when paused.
    public static func menuBarImage(filled: Bool, height: CGFloat = 17) -> NSImage {
        let w = (height * bounds.width / bounds.height).rounded(.up) + 1
        let img = NSImage(size: NSSize(width: w, height: height), flipped: false) { rect in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            let t = fit(rect.insetBy(dx: 0.5, dy: 0.5))
            let body = outlinePath(t)
            cg.setFillColor(.black); cg.setStrokeColor(.black)
            if filled {
                cg.addPath(body); cg.fillPath()
                cg.setBlendMode(.clear)
                cg.addPath(pill(wheelSlot, t)); cg.fillPath()
                cg.setBlendMode(.normal)
                cg.addPath(pill(wheel.insetBy(dx: 1, dy: 4), t)); cg.fillPath()
            } else {
                cg.setLineWidth(1.2); cg.setLineJoin(.round)
                cg.addPath(outlinePath(fit(rect.insetBy(dx: 1.1, dy: 1.1)))); cg.strokePath()
                let ti = fit(rect.insetBy(dx: 1.1, dy: 1.1))
                cg.addPath(pill(wheel.insetBy(dx: 0, dy: 2), ti)); cg.fillPath()
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}
