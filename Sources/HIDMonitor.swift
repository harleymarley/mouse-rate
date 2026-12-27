// HIDMonitor.swift
// Counts the raw reports each connected mouse sends to this Mac. That is the mouse's real polling rate, measured
// below the browser and below macOS event coalescing, which is why every website on a Mac shows 60 or 120.
//
// The counting runs on its own thread. The main thread is busy drawing at the screen's refresh rate, and if the
// reports were handled there, they would be picked up about once per frame, which is the very problem this app
// gets around.
//
// What this file does NOT do: it never reads which buttons you press or where the pointer is, never stores
// anything, and never talks to the network. It only notes that a report arrived, and when.

import Foundation
import QuartzCore
import IOKit
import IOKit.hid

struct MouseDevice: Equatable {
    let name: String
    let transport: String
    /// A trackpad counts as a mouse to macOS. It isn't what people come to test.
    var isTrackpad: Bool { name.localizedCaseInsensitiveContains("trackpad") }
    var isBluetooth: Bool { transport.localizedCaseInsensitiveContains("bluetooth") }
    /// Most receivers only say their own name, so the mouse's name isn't known.
    var isReceiver: Bool {
        name.range(of: #"receiver|\blink\b|dongle|\bbolt\b|unifying|lightspeed|hyperspeed|wireless adapter|2\.4g|^mouse$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    init(_ device: IOHIDDevice) {
        let product = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        name = product.isEmpty ? "Mouse" : product
        transport = (IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String) ?? "Unknown"
    }

    init(name: String, transport: String) { self.name = name; self.transport = transport }
}

/// Everything macOS calls a mouse or a pointer.
private let miceOnly: CFArray = [
    [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse],
    [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Pointer],
] as CFArray

/// Which mice are connected. macOS answers this without any permission.
final class MouseList: ObservableObject {
    @Published private(set) var mice: [MouseDevice] = []
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))

    init(fixed: [MouseDevice]? = nil) {
        if let f = fixed { mice = f; return }
        IOHIDManagerSetDeviceMatchingMultiple(manager, miceOnly)
        let me = Unmanaged.passUnretained(self).toOpaque()
        let changed: IOHIDDeviceCallback = { context, _, _, _ in
            guard let context = context else { return }
            let list = Unmanaged<MouseList>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async { list.look() }
        }
        IOHIDManagerRegisterDeviceMatchingCallback(manager, changed, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, changed, me)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        look()
    }

    private func look() {
        let found = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []).map { MouseDevice($0) }.filter { !$0.isTrackpad }
        var once: [MouseDevice] = []
        for m in found.sorted(by: { $0.name < $1.name }) where !once.contains(m) { once.append(m) }
        if once != mice { mice = once }
    }
}

final class HIDMonitor {
    /// What macOS says when Input Monitoring isn't allowed for this copy of the app.
    private static let refusals: Set<IOReturn> = [IOReturn(bitPattern: 0xE00002E2), IOReturn(bitPattern: 0xE00002C1)]   // not permitted, not privileged

    private(set) var running = false
    private(set) var lastOpenCode: IOReturn = 0
    var refused: Bool { HIDMonitor.refusals.contains(lastOpenCode) }

    /// Reports are only noted while the speed is being tested.
    var counting = false { didSet { lock.lock(); fresh = [:]; lock.unlock() } }

    // Shared between the counting thread and the main thread, behind `lock`.
    private let lock = NSLock()
    private var manager: IOHIDManager?
    private var runLoop: CFRunLoop?
    private var keyFor: [UnsafeMutableRawPointer: String] = [:]
    private var buffers: [UnsafeMutableRawPointer: UnsafeMutablePointer<UInt8>] = [:]
    private var devices: [String: MouseDevice] = [:]
    private var fresh: [String: [Double]] = [:]
    private var thread: Thread?

    /// Every connection that sent something since the last call, with the time of each report in milliseconds.
    func take() -> [(key: String, device: MouseDevice, times: [Double])] {
        lock.lock()
        defer { lock.unlock() }
        let out = fresh.compactMap { key, times in devices[key].map { (key: key, device: $0, times: times) } }
        fresh.removeAll(keepingCapacity: true)
        return out
    }

    // MARK: start listening, on a thread of its own

    private final class Opened { var code: IOReturn = kIOReturnError; var keep = false }

    /// Returns false when macOS doesn't let this copy of the app listen.
    @discardableResult
    func start() -> Bool {
        guard thread == nil else { return running }
        let opened = DispatchSemaphore(value: 0), result = Opened(), me = Unmanaged.passUnretained(self).toOpaque()

        let t = Thread {
            let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
            IOHIDManagerSetDeviceMatchingMultiple(m, miceOnly)
            IOHIDManagerRegisterDeviceMatchingCallback(m, { context, _, _, device in
                guard let context = context else { return }
                Unmanaged<HIDMonitor>.fromOpaque(context).takeUnretainedValue().matched(device)
            }, me)
            IOHIDManagerRegisterDeviceRemovalCallback(m, { context, _, _, device in
                guard let context = context else { return }
                Unmanaged<HIDMonitor>.fromOpaque(context).takeUnretainedValue().removed(device)
            }, me)
            IOHIDManagerScheduleWithRunLoop(m, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
            result.code = IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
            // This returns the error of the first mouse that failed to open, even when the others opened fine
            // (another mouse app can hold one connection for itself). Only a refusal means nothing can be counted.
            result.keep = !HIDMonitor.refusals.contains(result.code)
            if result.keep {
                self.lock.lock(); self.manager = m; self.runLoop = CFRunLoopGetCurrent(); self.lock.unlock()
            } else {
                IOHIDManagerClose(m, IOOptionBits(kIOHIDOptionsTypeNone))
                IOHIDManagerUnscheduleFromRunLoop(m, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
            }
            opened.signal()
            if result.keep { CFRunLoopRun() }   // reports are handled here
        }
        t.name = "Mouse Rate counting"
        t.qualityOfService = .userInteractive
        t.start()
        opened.wait()

        lastOpenCode = result.code
        guard result.keep else { return false }
        thread = t
        running = true
        return true
    }

    // MARK: stop, and start over for another mouse

    func stop() {
        lock.lock(); let rl = runLoop, m = manager; lock.unlock()
        var closed = true
        if let rl = rl, let m = m {
            let done = DispatchSemaphore(value: 0)
            // close it on its own thread, so no report can arrive halfway through
            CFRunLoopPerformBlock(rl, CFRunLoopMode.defaultMode.rawValue) {
                IOHIDManagerClose(m, IOOptionBits(kIOHIDOptionsTypeNone))
                IOHIDManagerUnscheduleFromRunLoop(m, rl, CFRunLoopMode.defaultMode.rawValue)
                CFRunLoopStop(rl)
                done.signal()
            }
            CFRunLoopWakeUp(rl)
            closed = done.wait(timeout: .now() + 2) == .success
        }
        lock.lock()
        if closed { for b in buffers.values { b.deallocate() } }   // if it never closed, leaving a few bytes is safer than freeing them
        buffers = [:]; keyFor = [:]; devices = [:]; fresh = [:]
        manager = nil; runLoop = nil
        lock.unlock()
        thread = nil
        running = false
    }

    // MARK: on the counting thread

    fileprivate func matched(_ device: IOHIDDevice) {
        let ptr = Unmanaged.passUnretained(device).toOpaque()
        let location = (IOHIDDeviceGetProperty(device, kIOHIDLocationIDKey as CFString) as? Int) ?? 0
        let about = MouseDevice(device)
        // Some receivers show up as more than one connection. Each one is counted on its own, and the busiest one
        // stands for the mouse. (Picking just the first one can land on a slower one, which is how a 1000 Hz mouse
        // once read 125.)
        let key = "\(about.name)|\(about.transport)|\(location)#\(UInt(bitPattern: ptr))"

        lock.lock()
        if keyFor[ptr] != nil { lock.unlock(); return }
        keyFor[ptr] = key
        devices[key] = about
        let size = max((IOHIDDeviceGetProperty(device, kIOHIDMaxInputReportSizeKey as CFString) as? Int) ?? 64, 8)
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        buffers[ptr] = buffer
        lock.unlock()

        IOHIDDeviceRegisterInputReportCallback(device, buffer, size, { context, _, sender, _, _, _, length in
            guard let context = context, let sender = sender, length > 0 else { return }
            Unmanaged<HIDMonitor>.fromOpaque(context).takeUnretainedValue().report(from: sender)
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
    }

    fileprivate func removed(_ device: IOHIDDevice) {
        let ptr = Unmanaged.passUnretained(device).toOpaque()
        lock.lock()
        if let key = keyFor.removeValue(forKey: ptr) { devices.removeValue(forKey: key); fresh.removeValue(forKey: key) }
        // The buffer is freed only after the device is gone, so no callback can still write to it.
        if let b = buffers.removeValue(forKey: ptr) { b.deallocate() }
        lock.unlock()
    }

    fileprivate func report(from sender: UnsafeMutableRawPointer) {
        let t = CACurrentMediaTime() * 1000
        lock.lock()
        if counting, let key = keyFor[sender] { fresh[key, default: []].append(t) }
        lock.unlock()
    }
}

#if TESTING
extension HIDMonitor {
    func pretendRunning() { running = true }
    fileprivate func add(_ key: String, _ device: MouseDevice, _ times: [Double]) { lock.lock(); devices[key] = device; if counting { fresh[key, default: []] += times }; lock.unlock() }
    func inject(_ device: MouseDevice, _ times: [Double]) { add(device.name + "#test", device, times) }
}
#endif
