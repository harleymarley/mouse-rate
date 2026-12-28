// Robot.swift
// Only in test builds (TESTING=1). Takes the whole test in the real window, with made-up mouse events and a made-up
// 1000 Hz mouse, and writes down what the window said. Run the app with --robot, or with --robot broken for a mouse
// with a worn button and a skipping wheel. With --robot silent the pointer moves but no reports arrive, and the app
// should go on to the permission.

import SwiftUI
import AppKit

final class Robot {
    private let flow: Flow
    private let broken: Bool
    private let silent = CommandLine.arguments.contains("silent")
    private var out = ""
    private var angle = 0.0, last = Screen.start, busy = false, moving: Timer?, sent = 0.0
    private let mouse = MouseDevice(name: "MX Master 3S", transport: "USB")
    static var running: Robot?

    static func start(_ flow: Flow) -> Bool {
        let a = CommandLine.arguments, d = UserDefaults.standard
        if let next = d.string(forKey: "robotNext") {      // opened again by the copy that just moved itself
            d.removeObject(forKey: "robotNext")
            running = Robot(flow, broken: false)
            running?.out = (try? String(contentsOfFile: "/tmp/mouse_rate_robot.txt", encoding: .utf8)) ?? ""
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { running?.moved(next) }
            return true
        }
        guard a.contains("--robot") else { return false }
        running = Robot(flow, broken: a.contains("broken"))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { running?.go() }
        return true
    }

    private init(_ flow: Flow, broken: Bool) { self.flow = flow; self.broken = broken }

    private var window: NSWindow { NSApp.windows.first { $0.isVisible && $0.styleMask.contains(.titled) }! }
    private var height: CGFloat { window.contentView!.bounds.height }
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private func say(_ s: String) {
        out += s + "\n"
        try? out.write(toFile: "/tmp/mouse_rate_robot.txt", atomically: true, encoding: .utf8)
        print(s)
    }

    private func cpu() -> Double { var u = rusage(); getrusage(RUSAGE_SELF, &u); return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6 }
    private func wait(_ s: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: f) }

    /// `p` counts from the top left, like everything in the window.
    private func send(_ type: NSEvent.EventType, _ p: CGPoint) {
        let e = NSEvent.mouseEvent(with: type, location: CGPoint(x: p.x, y: height - p.y), modifierFlags: [], timestamp: now, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        window.sendEvent(e)
    }

    private func click(_ p: CGPoint, right: Bool = false, held: Double = 0.05, _ then: @escaping () -> Void = {}) {
        send(right ? .rightMouseDown : .leftMouseDown, p)
        wait(held) { self.send(right ? .rightMouseUp : .leftMouseUp, p); then() }
    }

    private func report(_ s: String) {
        say("\(s) [\(flow.screen.rawValue)] \(flow.stage.headline.joined(separator: " ")) | \(flow.text) | \(flow.actions.map(\.title).joined(separator: ", "))")
    }

    private func go() {
        say("window \(Int(window.frame.width))x\(Int(window.frame.height)), scale \(window.backingScaleFactor), key \(window.isKeyWindow)")
        report("start")
        if CommandLine.arguments.contains("race") { race(); return }
        if CommandLine.arguments.contains("install") { install(); return }
        if CommandLine.arguments.contains("colors") { colors([.blue, .mono, .teal]); return }
        // a real press on the real button
        let z = Sizes(window.contentView!.bounds.size)
        let c0 = cpu()
        wait(3) {
            self.say(String(format: "processor while the start page waits: %.1f%%", (self.cpu() - c0) / 3 * 100))
            self.press("Start the test", z) { self.flow.screen != .start }
        }
        wait(5) { self.steps() }
    }

    /// Clicks down the left column until the button reacts, so the button has to be where a person sees it.
    private func press(_ what: String, _ z: Sizes, _ done: @escaping () -> Bool) {
        var y = z.h * 0.35
        func next() {
            if done() { say("pressed \(what) at y \(Int(y))"); return }
            y += 12
            if y > z.h * 0.9 { say("MISSED \(what)"); return }
            click(CGPoint(x: z.side + 60, y: y)) { self.wait(0.03) { next() } }
        }
        next()
    }

    /// --robot colors: changes the color set a few times and checks that the mouse follows.
    private func colors(_ left: [Look]) {
        guard let look = left.first else { say("done"); wait(0.5) { NSApp.terminate(nil) }; return }
        flow.choose(look)
        let from = now
        func check() {
            if flow.stage.art?.look == look { say(String(format: "%@ after %.0f ms", look.label, (now - from) * 1000)); wait(0.3) { self.colors(Array(left.dropFirst())) } }
            else if now - from > 5 { say("NEVER: \(look.label)"); colors(Array(left.dropFirst())) }
            else { wait(0.02) { check() } }
        }
        check()
    }

    /// --robot install, started from a disk image: moves itself into Applications, opens again from there, and goes
    /// to the list. It checks where the panel is, and draws this app's own windows into pictures.
    private func install() {
        say("running from \(Bundle.main.bundlePath), installed \(Home.installed), older copy \(Home.older?.path ?? "none")")
        flow.pretendNeedsList()
        flow.begin()
        report("first screen")
        UserDefaults.standard.set("allow", forKey: "robotNext")
        if !CommandLine.arguments.contains("--ask") { UserDefaults.standard.set(true, forKey: "robotQuiet") }     // macOS won't show its question
        UserDefaults.standard.synchronize()
        flow.actions.first { $0.id == "move" }?.run()
        wait(12) { self.report("STILL OPEN after moving"); UserDefaults.standard.removeObject(forKey: "robotNext"); NSApp.terminate(nil) }
    }

    private func moved(_ what: String) {
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Access.bundleID).count
        say("now running from \(Bundle.main.bundlePath), installed \(Home.installed), copies open \(others), macOS says \(Access.answer()), a fresh process says \(Access.freshAnswer())")
        say("volumes: \((try? FileManager.default.contentsOfDirectory(atPath: "/Volumes"))?.joined(separator: ", ") ?? "?")")
        report("screen after moving")
        draw(window.contentView!, "window")
        let settings = "com.apple.systempreferences", wasOpen = !NSRunningApplication.runningApplications(withBundleIdentifier: settings).isEmpty
        flow.actions.first { $0.id == "open" }?.run()
        wait(7) {
            let h = self.flow.helper!, p = h.shownPanel
            self.report("after opening the list")
            self.say("System Settings window \(h.target.map { "\($0)" } ?? "not found"), panel \(p.map { "\($0.frame), visible \($0.isVisible)" } ?? "none"), in front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")")
            if let v = p?.contentView { self.draw(v, "panel") }
            self.say("in the list: \(Access.freshAnswer()), the panel says \(h.stage)")
            self.wait(4) {
                self.say("a little later the panel says \(h.stage)")
                if let v = p?.contentView { self.draw(v, "panel_later") }
                h.inList = true
                self.wait(0.5) {
                    if let v = p?.contentView { self.draw(v, "panel_switch") }
                    UserDefaults.standard.removeObject(forKey: "robotQuiet")
                    if !wasOpen { NSRunningApplication.runningApplications(withBundleIdentifier: settings).forEach { $0.terminate() } }
                    self.wait(1.5) {
                        self.say("panel hides when System Settings is closed: \(p?.isVisible == false)")
                        self.flow.skip()
                        self.report("skipped the speed")
                        self.say("done")
                        self.wait(0.5) { NSApp.terminate(nil) }
                    }
                }
            }
        }
    }

    /// Draws one of this app's own views into a file.
    private func draw(_ v: NSView, _ name: String) {
        guard let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: r)
        try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "/tmp/mouse_rate_\(name).png"))
    }

    /// --robot race: only the clicking, for longer, to see how much work the drawing is.
    private func race() {
        flow.go(.speed)
        let spot = CGPoint(x: 500, y: 640)
        var gaps: [Double] = [], last = 0.0, n = 0
        let keep = flow.stage.onFrame
        flow.stage.onFrame = { t, dt in if last > 0 { gaps.append(t - last) }; last = t; return keep?(t, dt) ?? false }
        let c0 = cpu(), t0 = now
        let t = Timer(timeInterval: 0.13, repeats: true) { _ in
            n += 1
            if self.flow.screen != .speed { self.flow.go(.speed) }
            self.click(spot, held: 0.05)
        }
        RunLoop.main.add(t, forMode: .common)
        wait(12) {
            t.invalidate()
            let s = gaps.sorted()
            self.say(String(format: "12 s of fast clicking: %d clicks sent, processor %.0f%%, %d frames, middle gap %.1f ms, 95%% under %.1f, longest %.1f", n, (self.cpu() - c0) / (self.now - t0) * 100, s.count, s[s.count / 2], s[s.count * 95 / 100], s.last!))
            NSApp.terminate(nil)
        }
    }

    private func steps() {
        report("after start")
        say("macOS says \(Access.answer()) to Input Monitoring, and the app needs it: \(flow.needsList)")
        guard flow.screen == .move else { say("WRONG: the speed should come right after the start button"); wait(0.5) { NSApp.terminate(nil) }; return }
        circles()
        if silent {
            wait(5) { self.report("nothing arrived"); self.say("the app needs the permission now: \(self.flow.needsList)"); self.say("done"); self.wait(0.5) { NSApp.terminate(nil) } }
        } else { watch() }
    }

    private func circles() {
        let c0 = cpu(), t0 = now
        moving = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            guard self.flow.screen == .move else {
                t.invalidate()
                self.say(String(format: "processor while moving: %.0f%%, the step took %.1f s", (self.cpu() - c0) / (self.now - t0) * 100, self.now - t0))
                return
            }
            self.angle += 0.07
            // straight to the view, because a window only passes movement on when a real pointer is over it
            let at = CGPoint(x: 560 + cos(self.angle) * 200, y: self.height - 380 - sin(self.angle) * 150)
            (self.flow.stage.view as? CaptureView)?.mouseMoved(with: NSEvent.mouseEvent(with: .mouseMoved, location: at, modifierFlags: [], timestamp: self.now, windowNumber: self.window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!)
            let t1 = CACurrentMediaTime() * 1000
            if self.sent == 0 { self.sent = t1 - 8 }
            var times: [Double] = []
            while self.sent < t1 { self.sent += 1; times.append(self.sent) }
            if !self.silent { self.flow.game.pretend(self.mouse, times) }
        }
        RunLoop.main.add(moving!, forMode: .common)
    }

    /// Does the next thing whenever a new screen comes up.
    private func watch() {
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            if self.flow.screen != self.last { self.last = self.flow.screen; self.busy = false }
            if self.busy { return }
            self.busy = true
            self.act()
        }
        RunLoop.main.add(t, forMode: .common)
    }

    private func act() {
        let z = Sizes(window.contentView!.bounds.size), spot = CGPoint(x: z.w * 0.4, y: z.h * 0.8)
        switch flow.screen {
        case .moved, .clicked, .wheeled:
            wait(2.2) { self.report("result"); let s = self.flow.screen; self.press(self.flow.actions[0].title, z) { self.flow.screen != s } }
        case .left, .right:
            let right = flow.screen == .right
            wait(1.2) {
                for i in 0..<5 { self.wait(Double(i) * 0.3) { self.click(spot, right: right) } }
                if self.broken && !right { self.wait(0.64) { self.click(spot, held: 0.01) }; self.wait(0.70) { self.click(spot, held: 0.02) } }
            }
        case .wheel:
            wait(1) {
                let view = self.flow.stage.view as! CaptureView
                var n = 0
                let t = Timer(timeInterval: 0.09, repeats: true) { t in
                    guard self.flow.screen == .wheel else { t.invalidate(); return }
                    n += 1
                    var way: Int32 = (n / 25) % 2 == 0 ? -1 : 1
                    if self.broken && n % 25 == 12 { way = -way }
                    if let c = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: way, wheel2: 0, wheel3: 0) { c.timestamp = UInt64(self.now * 1e9); view.scrollWheel(with: NSEvent(cgEvent: c)!) }
                }
                RunLoop.main.add(t, forMode: .common)
            }
        case .speed:
            wait(1.2) {
                let c0 = self.cpu(), t0 = self.now
                let t = Timer(timeInterval: 0.13, repeats: true) { t in
                    guard self.flow.screen == .speed else { t.invalidate(); self.say(String(format: "processor while clicking fast: %.0f%%", (self.cpu() - c0) / (self.now - t0) * 100)); return }
                    self.click(spot, held: 0.05)
                }
                RunLoop.main.add(t, forMode: .common)
            }
        case .end:
            wait(3) {
                self.report("end")
                self.say("boxes " + self.flow.tiles.map { "\($0.big)\($0.unit) \($0.part) \($0.how)\($0.wrong ? " WRONG" : "")" }.joined(separator: " / "))
                self.say("comment " + self.flow.comment)
                let code = self.flow.shareURL!.absoluteString.components(separatedBy: "#post=")[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
                self.say("share " + (String(data: Data(base64Encoded: code + String(repeating: "=", count: (4 - code.count % 4) % 4))!, encoding: .utf8) ?? "?"))
                self.say("done")
                if !CommandLine.arguments.contains("stay") { self.wait(1) { NSApp.terminate(nil) } }
            }
        default: break
        }
    }
}
