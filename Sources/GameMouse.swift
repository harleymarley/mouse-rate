// GameMouse.swift
// Counts each mouse's reports the way games read a mouse, through Apple's GameController framework. While the app's own
// window is in front, macOS hands it every report the mouse sends, and it doesn't ask for a permission. (Ordinary mouse
// events only come about once per screen refresh, which is why every website on a Mac shows 60 or 120.)
//
// The counting runs on its own queue, for the same reason as in HIDMonitor.swift: the main thread is busy drawing.
//
// What this file does NOT do: it ignores how far the mouse moved, never looks at the buttons, never stores anything,
// and never talks to the network. It only notes that a report arrived, and when.

import Foundation
import QuartzCore
import GameController

/// Every connection that sent something, with the time of each report in milliseconds.
typealias Reports = [(key: String, device: MouseDevice, times: [Double])]

final class GameMouse {
    /// Before macOS 14 this isn't reliable on MacBooks (SDL, which many games use, leaves it off there too). On macOS 13,
    /// HIDMonitor.swift does the counting, and that one needs a permission.
    static var works: Bool { if #available(macOS 14, *) { return true } else { return false } }

    /// Reports are only noted while the speed is being tested.
    var counting = false { didSet { lock.lock(); fresh = [:]; noting = counting; lock.unlock() } }

    private let queue = DispatchQueue(label: "Mouse Rate counting", qos: .userInteractive)
    private var watching: [NSObjectProtocol] = []

    // Shared between the counting queue and the main thread, behind `lock`.
    private let lock = NSLock()
    private var noting = false
    private var devices: [String: MouseDevice] = [:]
    private var fresh: [String: [Double]] = [:]

    /// Finds the mice that are connected, and the ones that come later.
    func start() {
        guard watching.isEmpty, GameMouse.works else { return }
        let center = NotificationCenter.default
        watching = [
            center.addObserver(forName: .GCMouseDidConnect, object: nil, queue: .main) { [weak self] n in if let m = n.object as? GCMouse { self?.add(m) } },
            center.addObserver(forName: .GCMouseDidDisconnect, object: nil, queue: .main) { [weak self] n in if let m = n.object as? GCMouse { self?.remove(m) } },
        ]
        GCMouse.mice().forEach(add)
    }

    /// Every connection that sent something since the last call.
    func take() -> Reports {
        lock.lock()
        defer { lock.unlock() }
        let out = fresh.compactMap { key, times in devices[key].map { (key: key, device: $0, times: times) } }
        fresh.removeAll(keepingCapacity: true)
        return out
    }

    private func key(_ m: GCMouse) -> String { "game#\(UInt(bitPattern: ObjectIdentifier(m).hashValue))" }

    private func add(_ m: GCMouse) {
        let key = self.key(m), name = (m.vendorName ?? "").trimmingCharacters(in: .whitespaces)
        lock.lock()
        devices[key] = MouseDevice(name: name.isEmpty ? "Mouse" : name, transport: "Unknown")
        lock.unlock()
        m.handlerQueue = queue
        m.mouseInput?.mouseMovedHandler = { [weak self] _, _, _ in self?.report(key) }
    }

    private func remove(_ m: GCMouse) {
        m.mouseInput?.mouseMovedHandler = nil
        lock.lock()
        devices[key(m)] = nil
        fresh[key(m)] = nil
        lock.unlock()
    }

    /// On the counting queue.
    private func report(_ key: String) {
        let t = CACurrentMediaTime() * 1000
        lock.lock()
        if noting { fresh[key, default: []].append(t) }
        lock.unlock()
    }
}

#if TESTING
extension GameMouse {
    /// Reports from a mouse that doesn't exist.
    func pretend(_ device: MouseDevice, _ times: [Double]) {
        lock.lock()
        devices[device.name] = device
        if noting { fresh[device.name, default: []] += times }
        lock.unlock()
    }
}
#endif
