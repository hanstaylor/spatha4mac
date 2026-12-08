import Foundation
import SpathaCore

// usage:
//   spatha-cli listen [seconds]
//   spatha-cli read
//   spatha-cli set-dpi <stage 1-4> <dpi>
//   spatha-cli set-led <zone 0-3> <mode> <brightness 0-100> <rrggbb>
//   spatha-cli raw <cmd hex> [param bytes hex...]
//   spatha-cli save
let args = Array(CommandLine.arguments.dropFirst())
setvbuf(stdout, nil, _IOLBF, 0)

func usage() -> Never {
    print("usage: spatha-cli listen [s] | read | set-dpi <1-4> <dpi> | set-led <zone> <mode> <0-100> <rrggbb> | raw <cmd> [bytes] | save")
    exit(1)
}

func hex(_ b: [UInt8], _ n: Int = 20) -> String { b.prefix(n).map { String(format: "%02x", $0) }.joined(separator: " ") }

guard let cmd = args.first else { usage() }

if cmd == "listen" {
    let seconds = args.count > 1 ? Double(args[1]) ?? 30 : 30
    let mon = InputMonitor()
    let start = Date()
    mon.onEvent = { ev in
        print(String(format: "%6.2f  %@  %@", ev.time.timeIntervalSince(start), ev.isPress ? "down" : "up  ", ev.label))
    }
    for i in mon.start() { print("interface \(i.name): \(i.resultText)") }
    CFRunLoopRunInMode(.defaultMode, seconds, false)
    exit(0)
}

let cfg = SpathaConfig()
do {
    switch cmd {
    case "read":
        let s = try cfg.readSettings()
        print("dpi stages: \(s.dpi)  polling: \(s.pollingHz) Hz  debounce: \(s.debounceMs) ms  snapping: \(s.angleSnapping)")
        for z in LEDZone.physical {
            let l = try cfg.readLED(z)
            print(String(format: "%@: mode %d  brightness %d  color #%02x%02x%02x  dir %d speed %d",
                         z.title, l.mode, l.brightness, l.r, l.g, l.b, l.direction, l.speed))
        }
    case "set-dpi":
        guard args.count == 3, let st = Int(args[1]), (1...4).contains(st), let dpi = Int(args[2]) else { usage() }
        try cfg.setDPI(stage: st - 1, dpi: dpi)
        print("dpi stages now: \(try cfg.readSettings().dpi)")
    case "set-led":
        guard args.count == 5, let zi = Int(args[1]), let z = LEDZone(rawValue: zi), let m = Int(args[2]),
              let br = Int(args[3]), let rgb = Int(args[4], radix: 16) else { usage() }
        try cfg.setLED(z, LEDState(mode: m, brightness: br, r: rgb >> 16 & 0xFF, g: rgb >> 8 & 0xFF, b: rgb & 0xFF))
        let l = try cfg.readLED(z == .all ? .logo : z)
        print(String(format: "led now: mode %d  brightness %d  color #%02x%02x%02x", l.mode, l.brightness, l.r, l.g, l.b))
    case "raw":
        guard args.count >= 2, let c = UInt16(args[1], radix: 16) else { usage() }
        print(hex(try cfg.query(c, args.dropFirst(2).compactMap { UInt8($0, radix: 16) }), 32))
    case "save":
        try cfg.save()
        print("saved")
    default:
        usage()
    }
} catch {
    print("error: \(error.localizedDescription)")
    exit(2)
}
