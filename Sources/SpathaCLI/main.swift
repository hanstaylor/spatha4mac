import Foundation
import SpathaCore

// usage: spatha-cli listen [seconds]
let args = CommandLine.arguments
guard args.count > 1, args[1] == "listen" else {
    print("usage: spatha-cli listen [seconds]")
    exit(1)
}
let seconds = args.count > 2 ? Double(args[2]) ?? 30 : 30
setvbuf(stdout, nil, _IOLBF, 0)
print("karabiner running: \(karabinerIsRunning())")
let mon = InputMonitor()
let start = Date()
mon.onEvent = { ev in
    print(String(format: "%6.2f  %@  %@", ev.time.timeIntervalSince(start), ev.isPress ? "down" : "up  ", ev.label))
}
for i in mon.start() { print("interface \(i.name): \(i.resultText)") }
CFRunLoopRunInMode(.defaultMode, seconds, false)
