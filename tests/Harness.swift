// Harness.swift
// Only in test builds (TESTING=1). Draws every screen into pictures and runs the test with a made-up mouse,
// so the app can be checked without anyone sitting in front of it.

import SwiftUI
import AppKit

enum Harness {
    static func run() -> Bool {
        let a = CommandLine.arguments
        func value(_ flag: String) -> String? { a.firstIndex(of: flag).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
        if let folder = value("--pictures") {
            _ = NSApplication.shared
            MainActor.assumeIsolated { pictures(folder, only: value("--only"), size: value("--size"), looks: value("--looks")) }
            return true
        }
        if a.contains("--rules") { rules(); return true }
        return false
    }

    static let mouse = MouseDevice(name: "MX Master 3S", transport: "Bluetooth")

    @MainActor static func flow(_ look: Look) -> Flow {
        let f = Flow(monitor: HIDMonitor(), mice: MouseList(fixed: [mouse]))
        f.stage.manual = true
        f.cheeky = !CommandLine.arguments.contains("--plain")
        f.choose(look)
        f.stage.look = look
        f.stage.icon = Brand.icon
        f.stage.art = Art(look: look, files: Art.Files(Bundle.main.url(forResource: "mouse", withExtension: nil))!)
        return f
    }

    /// Moves the clock by itself.
    static func pass(_ f: Flow, _ seconds: Double) { for _ in 0..<Int(seconds * 60) { clock += 1000 / 60; f.stage.frame(clock) } }
    static var clock = CACurrentMediaTime() * 1000

    @MainActor static func shot(_ f: Flow, _ size: CGSize, _ file: String) {
        let z = Sizes(size)
        f.stage.size = size
        f.stage.S = z.disc
        let view = ZStack(alignment: .topLeading) {
            f.look.desk.color
            TrailView(stage: f.stage, pulse: f.stage.trailPulse)
            MainContent(flow: f, z: z)
            WaterView(stage: f.stage, pulse: f.stage.waterPulse)
        }
        .coordinateSpace(name: "window").frame(width: size.width, height: size.height).environment(\.colorScheme, .dark)
        .environment(\.displayScale, CommandLine.arguments.contains("--sharp") ? 2 : 1)
        for turn in 0..<2 {     // the first pass tells the drawings where they are
            let r = ImageRenderer(content: view)
            r.scale = CommandLine.arguments.contains("--sharp") ? 2 : 1
            let image = r.cgImage
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            if turn == 1, let i = image { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file)) }
        }
    }

    @MainActor static func pictures(_ folder: String, only: String?, size: String?, looks: String?) {
        Pictures.on = true
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let wh = (size ?? "1240x780").split(separator: "x").compactMap { Double($0) }, s = CGSize(width: wh[0], height: wh[1])
        for look in Look.all where looks?.contains(look.id) ?? true {
            func want(_ n: String) -> Bool { only.map { $0.split(separator: ",").contains(Substring(n)) } ?? true }
            func save(_ f: Flow, _ n: String) { shot(f, s, "\(folder)/\(look.id)_\(n).png") }
            let screens: [(String, (Flow) -> Void)] = [
                ("start", { $0.go(.start); pass($0, 2) }),
                ("install", { $0.go(.install); pass($0, 1.5); $0.stage.lesson = 0.3 }),
                ("allow", { $0.go(.allow); pass($0, 1.5); $0.stage.lesson = 0.3 }),
                ("allow2", { $0.go(.allow); pass($0, 1.5); $0.stage.lesson = 0.8 }),
                ("move", { $0.pretendMove(0.45, 1000); pass($0, 0.4) }),
                ("moved", { $0.pretend(rate: 1000, device: mouse); $0.go(.moved); $0.endMeter(); pass($0, 1.5) }),
                ("moved125", { $0.pretend(rate: 133, device: mouse); $0.go(.moved); $0.endMeter(); pass($0, 1.5) }),
                ("left", { f in f.go(.left); pass(f, 1.2); for _ in 0..<3 { clock += 300; f.down(0, at: clock); pass(f, 0.1); f.up(0, at: clock + 60); pass(f, 0.18) }; clock += 300; f.down(0, at: clock); pass(f, 0.22) }),
                ("leftIdle", { $0.go(.left); pass($0, 2.6) }),
                ("right", { f in f.go(.right); pass(f, 1.2); clock += 300; f.down(2, at: clock); pass(f, 0.1) }),
                ("clicked", { f in f.pretendClicks(); f.go(.clicked); pass(f, 1.5) }),
                ("worn", { f in f.pretendClicks(worn: true); f.go(.clicked); pass(f, 1.5) }),
                ("wheel", { f in f.go(.wheel); pass(f, 2.2) }),
                ("wheeled", { $0.go(.wheeled); pass($0, 1.5) }),
                ("skips", { f in f.pretendWheel(bad: true); f.go(.wheeled); pass(f, 1.5) }),
                ("speed", { f in f.go(.speed); pass(f, 1.4) }),
                ("end", { f in f.pretend(rate: 1000, device: mouse); f.pretendClicks(); f.pretendWheel(bad: false); f.pretendRace(7.2); f.go(.end); pass(f, 1.5) }),
                ("endBad", { f in f.pretend(rate: 125, device: mouse); f.pretendClicks(worn: true); f.pretendWheel(bad: true); f.pretendRace(6.4); f.go(.end); pass(f, 1.5) }),
                ("endSkipped", { f in f.pretendClicks(); f.pretendWheel(bad: false); f.pretendRace(6.4); f.go(.end); pass(f, 1.5) }),
            ]
            for (name, act) in screens where want(name) {
                let f = flow(look)
                act(f)
                save(f, name)
                if name == "end" || name == "endBad", let png = Report.picture(f) { try? png.write(to: URL(fileURLWithPath: "\(folder)/\(look.id)_report_\(name).png")) }
            }
            if want("helper") {
                let f = flow(look), h = Helper(flow: f)
                h.refresh()
                for (i, m) in [Helper.Moment.drag, .turnOn, .done].enumerated() {
                    h.pretend(m)
                    let r = ImageRenderer(content: HelperView(helper: h))
                    r.scale = 2
                    if let c = r.cgImage { try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(folder)/\(look.id)_helper\(i).png")) }
                }
            }
        }
        print("pictures done")
    }

    // MARK: the rules, against what the website's probe.js says for the same presses

    static func rules() {
        var failed = 0
        func check(_ what: String, _ got: String, _ want: String) { if got != want { failed += 1; print("WRONG \(what): \(got), not \(want)") } }

        for hz in [66, 125, 250, 500, 1000, 2000, 4000, 8000] {
            var s = SpeedProbe(), t = 1000.0
            var batch: [Double] = []
            while !s.done && t < 60_000 { t += 1000 / Double(hz); batch.append(t); if batch.count >= max(1, hz / 60) { s.feed(batch); batch = [] } }
            let want = hz == 66 ? 66 : hz
            check("\(hz) Hz", "\(s.result)", "\(want)")
            check("\(hz) Hz takes 3.4 to 3.6 s", "\((3400...3650).contains(t - 1000))", "true")
        }
        // pauses don't count, and a mouse on Bluetooth that sends reports in pairs still reads right
        var p = SpeedProbe(), t = 0.0
        for i in 0..<2000 { t += i % 300 == 299 ? 900 : 1; p.feed([t]) }
        check("pauses", "\(Int(p.steady.rounded()) < 2000 && p.result == 1000)", "true")
        var b = SpeedProbe(); t = 0
        for _ in 0..<400 { t += 15; b.feed([t, t + 0.2]) }
        check("pairs at 133", "\(b.result)", "125")

        func clicks(_ events: [(Int, Double, Double)], racing: Bool = false) -> ButtonProbe { var c = ButtonProbe(); c.racing = racing; for e in events { _ = c.down(e.0, at: e.1); c.up(e.0, at: e.2) }; return c }
        check("5 good clicks", "\(clicks((0..<5).map { (0, Double($0) * 200, Double($0) * 200 + 60) }).faults)", "0")
        check("bounce on pressing", "\(clicks([(0, 0, 20), (0, 45, 90)]).faults)", "1")
        check("bounce on letting go", "\(clicks([(0, 0, 90), (0, 99, 101)]).faults)", "1")
        check("a real double click", "\(clicks([(0, 0, 60), (0, 140, 200)]).faults)", "0")
        check("racing at 14 a second", "\(clicks((0..<40).map { (0, Double($0) * 71, Double($0) * 71 + 45) }, racing: true).faults)", "0")
        check("racing with a bounce", "\(clicks([(0, 0, 10), (0, 20, 50)], racing: true).faults)", "1")
        check("left and right don't mix", "\(clicks([(0, 0, 30), (2, 40, 70)]).faults)", "0")
        check("its own extras aren't counted", "\(clicks([(0, 0, 20), (0, 45, 90), (0, 400, 460)]).count(0))", "2")

        func roll(_ way: String, every ms: Double = 40) -> WheelProbe { var w = WheelProbe(); for (i, c) in way.enumerated() { w.step(up: c == "u", at: Double(i) * ms) }; return w }
        check("a steady wheel", "\(roll("dddddddddduuuuuuuuuu").slips)", "0")
        check("one slip", "\(roll("ddddudddd").slips)", "1")
        check("two slips are bad", "\(roll("ddddudddduddd").bad)", "true")
        check("turning round", "\(roll("dddduuuudddduuuu").slips)", "0")
        check("wiggling", "\(roll("dududududu").slips)", "0")
        check("a slow turn back and forth", "\(roll("dddudd", every: 400).slips)", "0")

        for (hz, worn, bad, want) in [(8000, false, false, "A+"), (2000, false, false, "A+"), (1000, false, false, "A"), (900, false, false, "A"), (500, false, false, "B"), (250, false, false, "C"), (125, false, false, "D"), (66, false, false, "F"),
                                      (1000, true, false, "B"), (1000, false, true, "B"), (1000, true, true, "C"), (125, true, true, "F")] {
            check("grade for \(hz) \(worn) \(bad)", Grade.of(rate: hz, wornButton: worn, badWheel: bad)?.rawValue ?? "-", want)
        }
        check("no speed, no grade", Grade.of(rate: 0, wornButton: false, badWheel: false)?.rawValue ?? "-", "-")
        check("1234567", grouped(1_234_567), "1,234,567")
        print(failed == 0 ? "rules: all right" : "rules: \(failed) wrong")
        if failed > 0 { exit(1) }
    }
}
