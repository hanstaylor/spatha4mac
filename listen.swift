// Passive listener: prints HID input values from the Spatha X (non-exclusive, never seizes).
// usage: listen <seconds>
import Foundation
import IOKit.hid

let seconds = CommandLine.arguments.count > 1 ? Double(CommandLine.arguments[1]) ?? 30 : 30
let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(mgr, [kIOHIDVendorIDKey: 0x0B05, kIOHIDProductIDKey: 0x1979] as CFDictionary)

let start = Date()
var lastBeep = Date.distantPast
setvbuf(stdout, nil, _IOLBF, 0)

let cb: IOHIDValueCallback = { _, _, _, value in
    let el = IOHIDValueGetElement(value)
    let page = IOHIDElementGetUsagePage(el)
    let usage = IOHIDElementGetUsage(el)
    let v = IOHIDValueGetIntegerValue(value)
    // skip pointer motion noise (generic desktop X/Y) and padding
    if page == 0x01 && (usage == 0x30 || usage == 0x31) { return }
    if usage == 0xFFFFFFFF || page == 0 { return }
    let dev = IOHIDElementGetDevice(el)
    let iface = (IOHIDDeviceGetProperty(dev, "InterfaceNumber" as CFString) as? Int) ?? -1
    let t = Date().timeIntervalSince(start)
    print(String(format: "%6.2f iface=%d page=0x%04x usage=0x%04x value=%d", t, iface, page, usage, v))
    if v != 0 && Date().timeIntervalSince(lastBeep) > 0.15 {
        lastBeep = Date()
        DispatchQueue.global().async { let p = Process(); p.launchPath = "/usr/bin/afplay"; p.arguments = ["/System/Library/Sounds/Tink.aiff"]; try? p.run() }
    }
}
IOHIDManagerRegisterInputValueCallback(mgr, cb, nil)
IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
// open each interface individually so one blocked interface doesn't fail the rest
let devs = (IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>) ?? []
for d in devs {
    let iface = (IOHIDDeviceGetProperty(d, "InterfaceNumber" as CFString) as? Int) ?? -1
    let up = (IOHIDDeviceGetProperty(d, kIOHIDPrimaryUsagePageKey as CFString) as? Int) ?? -1
    let u = (IOHIDDeviceGetProperty(d, kIOHIDPrimaryUsageKey as CFString) as? Int) ?? -1
    let r = IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeNone))
    print("iface=\(iface) usagePage=0x\(String(up, radix: 16)) usage=\(u) open=0x\(String(UInt32(bitPattern: r), radix: 16))")
}
print("devices: \(devs.count)")
CFRunLoopRunInMode(.defaultMode, seconds, false)
print("done")
