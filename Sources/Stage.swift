// Stage.swift
// The mouse in the disc and everything that moves around it: it copies the person's hand, shows the next move by
// itself, jumps when it's clicked, squirts water, and fills the ring. It draws only while something is moving.
//
// This is the website's animation (test.js), so the numbers match it. Times are in milliseconds.

import SwiftUI
import AppKit

/// Every screen the app can show.
enum Screen: String {
    case start, install, allow          // before the test
    case move, moved                    // speed
    case left, right, clicked           // buttons
    case wheel, wheeled
    case speed                          // clicks a second
    case end
}

/// Tells one drawing to update. Each drawing has its own, so a drop of water doesn't redraw the headline.
final class Pulse: ObservableObject {
    @Published private(set) var beat = 0
    func now() { beat &+= 1 }
}

final class Stage {
    // MARK: what it's drawn with

    var look = Look.teal
    var art: Art?
    var cheeky = true
    /// Set by "Reduce motion" in System Settings: no water, no shaking, no flying letters.
    var still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    // where things are, in the window
    var size = CGSize(width: 1200, height: 760)
    var S: CGFloat = 540                        // the disc's diameter
    var disc = CGPoint(x: 860, y: 380)          // its middle

    let stagePulse = Pulse(), headPulse = Pulse(), trailPulse = Pulse(), waterPulse = Pulse()

    // MARK: what it's doing

    var screen = Screen.start
    var screenAt = 0.0
    var now = 0.0
    /// The flow's own part of every frame. Returns true while it needs another one.
    var onFrame: ((_ now: Double, _ dt: Double) -> Bool)?

    struct Pose { var zoom: CGFloat, x: CGFloat, y: CGFloat, turn: CGFloat }
    static let body: CGFloat = 492              // the mouse's length in the picture's units
    static let rest = Pose(zoom: 0.78, x: 260, y: 404, turn: -0.12)
    static let moving = Pose(zoom: 0.44, x: 260, y: 404, turn: 0)
    static let clicking = Pose(zoom: 1.24, x: 258, y: 319, turn: 0)
    static let rolling = Pose(zoom: 1.58, x: 262, y: 250, turn: 0)
    static let ending = Pose(zoom: 0.88, x: 256, y: 404, turn: 0)
    var want = Stage.rest

    /// A value that swings towards a target, like something on a spring.
    struct Spring {
        var v: CGFloat, speed: CGFloat = 0
        init(_ v: CGFloat) { self.v = v }
        mutating func go(to target: CGFloat, _ dt: CGFloat, _ stiff: CGFloat) -> CGFloat {
            let a = stiff * stiff * (target - v) - 2 * stiff * 0.86 * speed
            speed += a * dt
            v += speed * dt
            return abs(target - v) + abs(speed) * 0.05
        }
    }
    var zoom = Spring(0.7), fx = Spring(260), fy = Spring(404), turn = Spring(-0.3), px = Spring(0), py = Spring(0)
    var shown: CGFloat = 0                      // fades in once the pictures are ready

    // the person's pointer
    var pointer = CGPoint(x: -9999, y: -9999)
    private var hand = CGPoint.zero, center = CGPoint.zero, handAt = -1e12, handSeen = false
    private var offX: CGFloat = 0, offY: CGFloat = 0, offTurn: CGFloat = 0
    /// How long nothing has moved, so the mouse can show the circles itself.
    var lastMove = -1e12
    var demo: CGFloat = 0, demoAngle: CGFloat = 0

    struct Button { var press: CGFloat = 0, to: CGFloat = 0, glow: CGFloat = 0, want: CGFloat = 0, bad = false }
    var buttons: [Art.Key: Button] = [.left: Button(), .right: Button(), .forward: Button(), .back: Button()]
    var wheelTurn: CGFloat = 0, wheelSpeed: CGFloat = 0, wheelGlow: CGFloat = 0, wheelWant: CGFloat = 0, wheelBad = false

    enum RingStyle { case whole, five }
    var ringStyle = RingStyle.whole
    var ring: CGFloat = 0, ringTo: CGFloat = 0, ringFlash: CGFloat = 0

    var arrowOn = false, arrow: CGFloat = 0, arrowSide = -1, arrowHop: CGFloat = 0, arrowHopTo: CGFloat = 0, arrowBob: CGFloat = 0, arrowUp = false

    var leftLabel = "", rightLabel = "", labelAt = -1e12

    // the line on its back
    private(set) var line = "", lineColor: RGB?, lineBig = false
    private var lineFade: CGFloat = 0, linePop: CGFloat = 0, lineUntil = 0.0

    private var jolt = (x: CGFloat(0), y: CGFloat(0), turn: CGFloat(0), vx: CGFloat(0), vy: CGFloat(0), vturn: CGFloat(0))
    private struct Puff { let x: CGFloat, y: CGFloat, at: Double, color: RGB }
    private var puffs: [Puff] = []

    // MARK: the loop. It stops when nothing is moving

    private let loop = FrameLoop()
    private var previous = 0.0
    weak var view: NSView?
    /// Tests move the clock themselves.
    var manual = false

    init() { loop.onFrame = { [weak self] in self?.frame($0) } }

    func wake() {
        guard !manual, !loop.running else { return }
        previous = 0
        loop.start(for: view)
    }

    func frame(_ t: Double) {
        now = t
        let real = previous > 0 ? clamp((t - previous) / 1000, 0, 0.12) : 0.016
        let step = min(0.034, real), dt = CGFloat(step)
        previous = t
        var busy = false

        // Copy the person's hand: how far the pointer is from where it has been lately, so a circle anywhere is a circle here.
        let e = 1 - exp(-dt / 0.75)
        center.x += (hand.x - center.x) * e
        center.y += (hand.y - center.y) * e
        let wantDemo: CGFloat = screen == .move && t - lastMove > 700 ? 1 : 0
        demo += (wantDemo - demo) * min(1, dt * 9)
        if (wantDemo > 0 && !(still && demo > 0.99)) || (demo > 0.01 && wantDemo == 0) { busy = true }
        let gain = screen == .move ? S / 1000 : screen == .start ? S / 2400 : S / 9000
        let limit = screen == .move ? S * 0.205 : screen == .start ? S * 0.1 : S * 0.012
        var ox = (hand.x - center.x) * gain * 1.25, oy = (hand.y - center.y) * gain * 1.25
        let far = hypot(ox, oy)
        if far > limit { ox *= limit / far; oy *= limit / far }
        if still { ox *= 0.4; oy *= 0.4 }
        if demo > 0.01 {
            let angle = still ? -0.9 : CGFloat((t - screenAt) / 1000 * 3.7 - 1.2)
            ox = ox * (1 - demo) + cos(angle) * S * 0.205 * demo
            oy = oy * (1 - demo) + sin(angle) * S * 0.205 * demo
            demoAngle = angle
        }
        let lean = clamp((ox - offX) / max(0.004, dt) / S * 0.1, -0.22, 0.22)
        offTurn += ((screen == .move || screen == .start ? lean : 0) - offTurn) * min(1, dt * 7)
        offX = ox; offY = oy
        if t - handAt < 260 || abs(hand.x - center.x) + abs(hand.y - center.y) > 0.7 { busy = true }

        let quick: CGFloat = screen == .move ? 16 : 8.5
        var d = zoom.go(to: want.zoom, dt, 8.5) * 200
        d += fx.go(to: want.x, dt, 8.5) + fy.go(to: want.y, dt, 8.5)
        d += turn.go(to: want.turn + offTurn, dt, 10) * 100
        d += px.go(to: ox, dt, quick * 1.6) + py.go(to: oy, dt, quick * 1.6)
        if d > 0.12 { busy = true }

        if shake(dt) { busy = true }
        if splash(CGFloat(real)) { busy = true }
        if art != nil && shown < 1 { shown = min(1, shown + dt * 4); busy = true }
        if onFrame?(t, step) == true { busy = true }

        // buttons going down and up, and their color
        for key in Art.Key.allCases {
            guard var b = buttons[key] else { continue }
            let p0 = b.press, g0 = b.glow
            b.press = b.to > b.press ? min(1, b.press + dt * 26) : max(b.to, b.press - dt * 13)
            b.glow += (b.want - b.glow) * min(1, dt * 14)
            if abs(b.want - b.glow) < 0.02 { b.glow = b.want }
            if b.press != p0 || b.glow != g0 { busy = true }
            buttons[key] = b
        }
        if abs(wheelSpeed) > 0.4 { wheelTurn += wheelSpeed * dt; wheelSpeed *= pow(0.05, dt); busy = true }
        let w0 = wheelGlow
        wheelGlow += (wheelWant - wheelGlow) * min(1, dt * 12)
        if abs(wheelWant - wheelGlow) < 0.02 { wheelGlow = wheelWant }
        if wheelGlow != w0 { busy = true }

        if linePop < 1 { linePop = min(1, linePop + dt * 9); busy = true }
        if lineUntil > 0 {
            if t > lineUntil { lineFade -= dt * 6; if lineFade <= 0 { lineFade = 0; line = ""; lineUntil = 0 } }
            busy = true
        }
        if abs(ringTo - ring) > 0.001 { ring += (ringTo - ring) * min(1, dt * (ringStyle == .five ? 20 : 14)); busy = true }
        if ringFlash > 0 { ringFlash = max(0, ringFlash - dt * 2.4); busy = true }
        puffs.removeAll { t - $0.at > 430 }
        if !puffs.isEmpty || t - labelAt < 220 { busy = true }

        stagePulse.now()
        if letters(dt) { busy = true }
        if trail() { busy = true }
        if !busy { loop.stop() }
    }

    // MARK: telling it things

    func pointerMoved(to p: CGPoint, at t: Double) {
        pointer = p
        if !handSeen { handSeen = true; center = p }
        hand = p
        handAt = t
        wake()
    }

    func pointerLeft() { pointer = CGPoint(x: -9999, y: -9999); wake() }

    func set(_ key: Art.Key, _ change: (inout Button) -> Void) { change(&buttons[key]!); wake() }

    func press(_ key: Art.Key, _ on: Bool) { set(key) { $0.to = on ? 1 : 0; if on { $0.press = max($0.press, 0.55) } } }

    /// Lights the part to use next.
    func light(left: Bool = false, right: Bool = false, wheel: Bool = false) {
        set(.left) { $0.want = left ? 1 : 0 }
        set(.right) { $0.want = right ? 1 : 0 }
        wheelWant = wheel ? 1 : 0
    }

    /// Writes a line on the mouse's back. It stays until the next one, or for `ms`.
    func say(_ text: String, for ms: Double = 0, big: Bool = false, color: RGB? = nil) {
        line = text; lineColor = color; lineBig = big
        lineFade = 1; linePop = 0
        lineUntil = ms > 0 ? now + ms : 0
        lineCache = nil
        wake()
    }

    func hush() { line = ""; lineFade = 0; lineUntil = 0; lineCache = nil }
    var talking: Bool { !line.isEmpty }

    func showRing(_ style: RingStyle, _ v: CGFloat) { ringStyle = style; ring = v; ringTo = v }

    func bump(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        guard !still else { return }
        jolt.vx += x * S; jolt.vy += y * S; jolt.vturn += r
        wake()
    }

    /// A small wiggle when it says something new.
    func nod() { bump(0, 0, 0.9) }

    /// Rings a few times and settles, like something that just got slapped.
    private func shake(_ dt: CGFloat) -> Bool {
        let W: CGFloat = 44, Z: CGFloat = 0.15, h = dt / 3
        func ring(_ x: inout CGFloat, _ v: inout CGFloat, _ size: CGFloat) -> CGFloat {
            for _ in 0..<3 { v += (-W * W * x - 2 * W * Z * v) * h; x += v * h }
            let m = (abs(x) + abs(v) / W) * size
            if m < 0.12 { x = 0; v = 0; return 0 }
            return m
        }
        var j = jolt
        let left = ring(&j.x, &j.vx, 1) + ring(&j.y, &j.vy, 1) + ring(&j.turn, &j.vturn, S)
        jolt = j
        return left > 0
    }

    /// What a click does to the mouse: it jumps, and in cheeky mode it squirts.
    func slap(right: Bool, twice: Bool, power: CGFloat) {
        let side: CGFloat = right ? 1 : -1
        bump(side * (0.5 + 0.3 * power), 0.4, side * (1.4 + 0.8 * power))
        if cheeky && !twice { squirt(right ? 358 : 162, 190, side, power) }
        else { puff(right ? 325 : 197, 236, twice ? look.bad : look.isMono ? look.ringGo : .white) }
    }

    func puff(_ x: CGFloat, _ y: CGFloat, _ color: RGB) {
        guard !still else { return }
        let p = place(x, y)
        puffs.append(Puff(x: p.x, y: p.y, at: now, color: color))
        wake()
    }

    // MARK: where a spot on the mouse is

    /// Points per unit of the picture.
    private var unit: CGFloat { zoom.v * S / Stage.body }

    /// A spot on the mouse, in the disc's own coordinates.
    private func place(_ ux: CGFloat, _ uy: CGFloat) -> CGPoint {
        let u = unit, x = (ux - fx.v) * u, y = (uy - fy.v) * u, q = cos(turn.v), s = sin(turn.v)
        return CGPoint(x: S / 2 + px.v + x * q - y * s, y: S / 2 + py.v + x * s + y * q)
    }

    // MARK: water

    private struct Drop { var at: Double, x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat, r: CGFloat, pull: CGFloat, sticks: Double }
    private struct Damp { var x: CGFloat, y: CGFloat, y0: CGFloat, v: CGFloat, r: CGFloat, at: Double }
    private var drops: [Drop] = [], damp: [Damp] = [], wet = false
    var dropCount: Int { drops.count + damp.count }

    /// Water squirts out of whatever was just pressed, flies in an arc and falls off the window.
    func squirt(_ ux: CGFloat, _ uy: CGFloat, _ side: CGFloat, _ power: CGFloat) {
        guard !still, cheeky else { return }
        let q = place(ux, uy), x = disc.x + q.x - S / 2, y = disc.y + q.y - S / 2, G = S * 3.4
        let n = Int((15 + 12 * power).rounded())
        func random(_ a: CGFloat) -> CGFloat { CGFloat.random(in: -a...a) }
        let up = sqrt(2 * G * clamp(y - S * 0.04, S * 0.1, S * 0.4))
        let out = clamp((side < 0 ? x : size.width - x) * 1.7, S * 0.45, S * (1 + 0.7 * power))
        for i in 0..<n {
            let f = CGFloat(i) / CGFloat(max(1, n - 1)), k = 1 - f * 0.45, big = i % 4 == 0
            drops.append(Drop(at: now + Double(f) * 110, x: x + random(S * 0.012), y: y + random(S * 0.012),
                              vx: side * out * (k * .random(in: 0.35...1)) + random(S * 0.08),
                              vy: -up * k * .random(in: 0.5...1),
                              r: S * (big ? 0.0145 + 0.007 * .random(in: 0...1) : 0.006 + 0.0065 * .random(in: 0...1)),
                              pull: G, sticks: big && Double.random(in: 0...1) < 0.3 ? now + 240 + .random(in: 0...320) : 0))
        }
        wake()
    }

    private func splash(_ dt: CGFloat) -> Bool {
        if drops.isEmpty && damp.isEmpty { if wet { wet = false; waterPulse.now() }; return false }
        wet = true
        // a drop that hit the screen runs down it and dries
        damp = damp.compactMap { d in
            var w = d
            let age = (now - w.at) / 1000
            if age > 1.6 { return nil }
            w.v += (w.r * 13 - w.v) * dt * 1.2
            if age > 0.14 { w.y += w.v * dt }
            return w
        }
        drops = drops.compactMap { d in
            if now < d.at { return d }
            var w = d
            w.vy += w.pull * dt
            w.x += w.vx * dt
            w.y += w.vy * dt
            if w.sticks > 0 && now > w.sticks { damp.append(Damp(x: w.x, y: w.y, y0: w.y, v: 0, r: w.r * 1.35, at: now)); return nil }
            return w.y - w.r * 4 > size.height || w.x < -30 || w.x > size.width + 30 ? nil : w
        }
        waterPulse.now()
        return true
    }

    /// Round in front, pointed behind.
    private func addDrop(_ p: inout Path, _ x: CGFloat, _ y: CGFloat, _ vx: CGFloat, _ vy: CGFloat, _ r: CGFloat, _ tail: CGFloat) {
        let speed = max(0.0001, hypot(vx, vy)), ex = vx / speed, ey = vy / speed, l = r * tail
        if l < r * 1.15 { p.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)); return }
        let a = atan2(-ey, -ex), w = acos(r / l)
        p.move(to: CGPoint(x: x - ex * l, y: y - ey * l))
        p.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .radians(Double(a + w)), endAngle: .radians(Double(a - w) + .pi * 2), clockwise: false)
        p.closeSubpath()
    }

    func drawWater(_ g: GraphicsContext) {
        func shine(_ p: inout Path, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            p.addEllipse(in: CGRect(x: x - r * 0.54, y: y - r * 0.52, width: r * 0.48, height: r * 0.48))
        }
        for w in damp {
            let age = (now - w.at) / 1000, s = CGFloat(min(1, age / 0.08)), r = w.r * (1.5 - 0.5 * s)
            var c = g
            c.opacity = min(1, (1.6 - age) / 0.5)
            var body = Path(), light = Path()
            addDrop(&body, w.x, w.y, 0, 1, r, 1 + max(0, w.y - w.y0) / r)
            shine(&light, w.x, w.y, r)
            c.fill(body, with: .color(look.water.color))
            c.fill(light, with: .color(.white))
        }
        var body = Path(), light = Path()
        for w in drops where now >= w.at {
            addDrop(&body, w.x, w.y, w.vx, w.vy, w.r, 1 + CGFloat(clamp((now - w.at) / 90, 0, 1)) * 1.9)
            if w.r > 5 { shine(&light, w.x, w.y, w.r) }
        }
        g.fill(body, with: .color(look.water.color))
        g.fill(light, with: .color(.white))
    }

    // MARK: one dot for every report the mouse sends

    private struct Dot { let x: CGFloat, y: CGFloat, at: Double }
    private var dots: [Dot] = [], dotFrom: CGPoint?
    var trailOn = false { didSet { if !trailOn { dotFrom = nil } } }
    private static let dotLife = 900.0

    /// The reports that arrived since the last frame, spread along the way the pointer went.
    func addDots(_ n: Int, to p: CGPoint, at t: Double) {
        let from = dotFrom ?? p
        dotFrom = p
        guard trailOn, n > 0, pointer.x > -9000 else { return }
        let count = min(n, 40)   // more than this in one frame is a solid line anyway
        for i in 1...count {
            let k = CGFloat(i) / CGFloat(count)
            dots.append(Dot(x: from.x + (p.x - from.x) * k, y: from.y + (p.y - from.y) * k, at: t))
        }
        if dots.count > 3000 { dots.removeFirst(dots.count - 3000) }
        wake()
    }

    private func trail() -> Bool {
        if dots.isEmpty { return false }
        if let first = dots.firstIndex(where: { now - $0.at <= Stage.dotLife }) { if first > 0 { dots.removeFirst(first) } } else { dots.removeAll() }
        trailPulse.now()
        return true
    }

    func drawTrail(_ g: GraphicsContext) {
        guard !dots.isEmpty else { return }
        let steps = 6, r = clamp(size.width / 520, 2.6, 4)
        var paths = [Path](repeating: Path(), count: steps)
        for d in dots {
            let a = 1 - (now - d.at) / Stage.dotLife
            paths[clamp(Int(a * Double(steps)), 0, steps - 1)].addEllipse(in: CGRect(x: d.x - r, y: d.y - r, width: r * 2, height: r * 2))
        }
        for (i, p) in paths.enumerated() where !p.isEmpty {
            var c = g
            c.opacity = Double(i + 1) / Double(steps) * 0.85
            c.fill(p, with: .color(look.trail.color))
        }
    }

    // MARK: the big words. The letters lean away from the pointer

    struct Letter { let text: String, marked: Bool, x: CGFloat, line: Int, width: CGFloat; var dx: CGFloat = 0, dy: CGFloat = 0, vx: CGFloat = 0, vy: CGFloat = 0, wait = 0.0, on = false }
    private(set) var headline: [String] = [], mark: String?
    private(set) var letters: [Letter] = []
    var headSize: CGFloat = 90 { didSet { if headSize != oldValue { spell(fresh: false) } } }
    /// Where the headline sits in the window.
    var headAt = CGPoint.zero
    static let tracking: CGFloat = -0.025, leading: CGFloat = 0.98

    func write(_ lines: [String], mark: String? = nil) {
        if lines == headline { return }
        headline = lines
        self.mark = mark
        spell(fresh: true)
        wake()
    }

    static func headWidth(_ lines: [String], _ size: CGFloat) -> CGFloat {
        lines.map { line in line.map { Face.width(String($0), size, .heavy) + size * tracking }.reduce(0, +) }.max() ?? 0
    }

    private func spell(fresh: Bool) {
        var out: [Letter] = [], n = 0
        for (row, text) in headline.enumerated() {
            let chars = Array(text)
            var range: Range<Int>?
            if let m = mark, let r = text.range(of: m) { let from = text.distance(from: text.startIndex, to: r.lowerBound); range = from..<(from + m.count) }
            var x: CGFloat = 0
            for (i, ch) in chars.enumerated() {
                let w = Face.width(String(ch), headSize, .heavy) + headSize * Stage.tracking
                var l = Letter(text: String(ch), marked: range?.contains(i) ?? false, x: x, line: row, width: w)
                if fresh { if !still { l.dy = 46; l.wait = now + Double(n) * 9 } else { l.on = true } }
                else if n < letters.count { let o = letters[n]; l.dx = o.dx; l.dy = o.dy; l.vx = o.vx; l.vy = o.vy; l.wait = o.wait; l.on = o.on }
                else { l.on = true }
                out.append(l)
                x += w
                n += 1
            }
        }
        letters = out
        headPulse.now()
    }

    private func letters(_ dt: CGFloat) -> Bool {
        var busy = false, moved = false
        let R = max(90, size.width * 0.085), f = dt * 60, rowHeight = headSize * Stage.leading
        for i in letters.indices {
            if now < letters[i].wait { busy = true; continue }
            var l = letters[i]
            if !l.on { l.on = true; moved = true }
            let cx = headAt.x + l.x + l.width / 2, cy = headAt.y + (CGFloat(l.line) + 0.5) * rowHeight
            let dx = cx + l.dx - pointer.x, dy = cy + l.dy - pointer.y, d = hypot(dx, dy)
            var tx: CGFloat = 0, ty: CGFloat = 0
            if !still && d < R && d > 0.1 { let q = pow(1 - d / R, 2) * R * 0.3; tx = dx / d * q; ty = dy / d * q }
            l.vx += (tx - l.dx) * 0.13 * f
            l.vy += (ty - l.dy) * 0.13 * f
            l.vx *= pow(0.73, f)
            l.vy *= pow(0.73, f)
            l.dx += l.vx * f
            l.dy += l.vy * f
            if abs(l.vx) + abs(l.vy) + abs(l.dx - tx) + abs(l.dy - ty) > 0.06 { busy = true; moved = true }
            else if (l.dx != 0 || l.dy != 0) && tx == 0 && ty == 0 { l.dx = 0; l.dy = 0; moved = true }
            letters[i] = l
        }
        if moved { headPulse.now() }
        return busy
    }

    /// `inset` is the room round the headline for letters that lean out of it.
    func drawHeadline(_ g: GraphicsContext, inset: CGFloat) {
        let row = headSize * Stage.leading, font = Face.ns(headSize, .heavy), base = row / 2 + (font.capHeight) / 2
        for l in letters where l.on {
            var c = g
            c.translateBy(x: inset + l.x + l.width / 2 + l.dx, y: inset + CGFloat(l.line) * row + row / 2 + l.dy)
            c.rotate(by: .degrees(Double(l.dx) * 0.3))
            if l.marked && look.isMono { c.fill(Path(CGRect(x: -l.width / 2 - 0.5, y: -row / 2, width: l.width + 1, height: row)), with: .color(.white)) }
            let color: Color = l.marked ? (look.isMono ? look.ink.color : look.go.color) : .white
            draw(c, l.text, font, color, x: headSize * Stage.tracking / -2, baseline: base - row / 2)
        }
    }

    /// Text centered on x, standing on a baseline.
    private func draw(_ g: GraphicsContext, _ text: String, _ font: NSFont, _ color: Color, x: CGFloat, baseline: CGFloat) {
        let t = g.resolve(Text(verbatim: text).font(Font(font as CTFont)).foregroundColor(color))
        let room = CGSize(width: 10_000, height: 10_000), m = t.measure(in: room), b = t.firstBaseline(in: room)
        g.draw(t, at: CGPoint(x: x - m.width / 2, y: baseline - b), anchor: .topLeading)
    }

    // MARK: drawing the disc

    /// The canvas is this much bigger than the disc on every side, for the arrow and the shaking.
    static let overflow: CGFloat = 0.16

    func drawDisc(_ g0: GraphicsContext, scale: CGFloat) {
        var g = g0
        g.translateBy(x: S * Stage.overflow, y: S * Stage.overflow)
        let R = S / 2, lw = S * 0.034, rr = R - lw / 2 - S * 0.012, middle = CGPoint(x: R, y: R)

        if demo > 0.01 {   // the path to follow, made of the same dots the person is about to make
            for i in 0..<40 {
                let ph = CGFloat(i) / 40 * .pi * 2, round = CGFloat.pi * 2
                let back = ((demoAngle - ph).truncatingRemainder(dividingBy: round) + round).truncatingRemainder(dividingBy: round)
                var c = g
                c.opacity = Double(demo * (0.28 + 0.72 * pow(1 - back / round, 2)))
                let q = S * 0.0085, x = R + S * 0.205 * cos(ph), y = R + S * 0.205 * sin(ph)
                c.fill(Path(ellipseIn: CGRect(x: x - q, y: y - q, width: q * 2, height: q * 2)), with: .color(look.dot.color))
            }
        }
        drawRing(g, middle, rr, lw)
        if screen == .allow || screen == .install { drawLesson(g) } else if let art = art { drawMouse(g, art, middle, rr, lw, scale) }

        for p in puffs {
            let a = CGFloat((now - p.at) / 420)
            guard a < 1 else { continue }
            var c = g
            c.opacity = Double(1 - a) * 0.9
            let r = S * (0.05 + 0.16 * (1 - pow(1 - a, 3)))
            c.stroke(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(p.color.color), lineWidth: S * 0.014 * (1 - a) + 1)
        }
        if arrow > 0.12 { drawArrow(g) }
    }

    /// The ring round the edge. When it's full, the step is done.
    private func drawRing(_ g: GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ lw: CGFloat) {
        let pen = StrokeStyle(lineWidth: lw, lineCap: .round), top = -CGFloat.pi / 2
        func arc(_ a: CGFloat, _ b: CGFloat) -> Path {
            var p = Path()
            p.addArc(center: c, radius: r, startAngle: .radians(Double(a)), endAngle: .radians(Double(b)), clockwise: false)
            return p
        }
        let whole = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        if ringStyle == .five {
            let gap = lw / r * 1.45, fifth = CGFloat.pi * 0.4
            for j in 0..<5 {
                let a = top + CGFloat(j) * fifth + gap / 2, b = top + CGFloat(j + 1) * fifth - gap / 2, v = clamp(ring * 5 - CGFloat(j), 0, 1)
                g.stroke(arc(a, b), with: .color(look.ring.color), style: pen)
                if v > 0.02 { g.stroke(arc(a, a + (b - a) * v), with: .color(look.ringGo.color), style: pen) }
            }
        } else {
            g.stroke(whole, with: .color(look.ring.color), style: pen)
            if ring > 0.003 { g.stroke(ring >= 1 ? whole : arc(top, top + .pi * 2 * ring), with: .color(look.ringGo.color), style: pen) }
        }
        if ringFlash > 0 {
            var c2 = g
            c2.opacity = Double(ringFlash)
            c2.stroke(whole, with: .color(.white), lineWidth: lw * (1 + ringFlash * 0.5))
        }
    }

    private func drawMouse(_ g0: GraphicsContext, _ art: Art, _ middle: CGPoint, _ rr: CGFloat, _ lw: CGFloat, _ scale: CGFloat) {
        let u = unit, R = middle.x, edge = zoom.v > 0.95 ? rr - lw / 2 - S * 0.006 : R + 1
        var outer = g0
        outer.opacity = Double(clamp(shown, 0, 1))
        outer.clip(to: Path(ellipseIn: CGRect(x: R - edge, y: R - edge, width: edge * 2, height: edge * 2)))
        outer.drawLayer { layer in
            var g = layer
            g.translateBy(x: R + px.v + jolt.x, y: R + py.v + jolt.y)
            g.rotate(by: .radians(Double(turn.v + jolt.turn)))
            g.scaleBy(x: u, y: u)
            g.translateBy(x: -fx.v, y: -fy.v)
            drawPicture(g, art, need: u * scale / Art.pixels)
            drawLabels(g)
            drawLine(g)
        }
    }

    /// The mouse with its buttons and wheel the way they are now.
    func drawPicture(_ g0: GraphicsContext, _ art: Art, need: CGFloat) {
        var g = g0
        g.draw(art.base.image(need), in: Art.frame)
        for key in Art.Key.allCases {
            guard let b = buttons[key], let part = art.parts[key], b.press > 0 || b.glow > 0 else { continue }
            let box = Art.box(key), lit = b.bad ? part.bad : part.lit, litDown = b.bad ? part.badDown : part.litDown
            if b.press > 0 {
                g.opacity = Double(b.press)
                g.blendMode = .destinationOut
                g.draw(part.cut.image(need), in: box)
                g.blendMode = .plusLighter
                g.draw(part.down.image(need), in: box)
                g.blendMode = .normal
            }
            if b.glow > 0 {
                if b.press < 1 { g.opacity = Double(b.glow); g.draw(lit.image(need), in: box) }
                if b.press > 0 { g.opacity = Double(b.glow * b.press); g.draw(litDown.image(need), in: box) }
            }
            g.opacity = 1
        }
        let f = ((Int(floor(wheelTurn)) % 8) + 8) % 8
        if f > 0 || wheelGlow > 0 {
            g.draw(art.wheel[f].image(need), in: Art.wheelBox)
            if wheelGlow > 0 { g.opacity = Double(wheelGlow); g.draw((wheelBad ? art.wheelBad : art.wheelLit[f]).image(need), in: Art.wheelBox); g.opacity = 1 }
        }
    }

    /// What a button is called, then how many times it has been pressed.
    private func drawLabels(_ g0: GraphicsContext) {
        for (text, key, x) in [(leftLabel, Art.Key.left, CGFloat(189)), (rightLabel, .right, 331)] where !text.isEmpty {
            let b = buttons[key]!, number = text.first!.isNumber
            let size: CGFloat = number ? (text.count > 1 ? 62 : 72) : text.count > 4 ? 26 : 30
            let pop = 1 + 0.22 * CGFloat(max(0, 1 - (now - labelAt) / 180)) * (number ? 1 : 0)
            var g = g0
            var color = look.print
            if let light = look.buttonText, b.glow > 0.4 { color = light } else { g.blendMode = .multiply }
            g.translateBy(x: x, y: (number ? 262 : 250) + b.press * 7)
            g.scaleBy(x: pop, y: pop * 0.93)
            draw(g, text, Face.ns(size, .heavy), color.color, x: 0, baseline: 0)
        }
    }

    private var lineCache: (key: String, size: CGFloat, lines: [String])?

    private func drawLine(_ g0: GraphicsContext) {
        guard lineFade > 0.01, !line.isEmpty else { return }
        let shut = screen == .left || screen == .right || screen == .speed, roll = screen == .wheel
        let middle: CGFloat = shut ? 412 : roll ? 352 : 486, color = lineColor ?? look.print
        var g = g0
        g.opacity = Double(min(1, lineFade))
        g.blendMode = .multiply
        let grow = 0.86 + 0.14 * min(1, linePop)
        if lineBig {
            let size: CGFloat = 190
            g.translateBy(x: 260, y: middle + size * 0.36)
            g.scaleBy(x: grow, y: grow * 0.95)
            if line == "✓" || line == "✕" { Stage.tick(g, line, size, color.color) }
            else { draw(g, line, Face.ns(size, .heavy), color.color, x: 0, baseline: 0) }
            return
        }
        let wide: CGFloat = roll ? 168 : shut ? 200 : 196, key = "\(line)|\(wide)"
        if lineCache?.key != key {
            var size: CGFloat = shut ? 22 : roll ? 17 : 30, lines = Face.lines(line, size: size, weight: .heavy, within: wide)
            if lines.count > 4 { size = 26; lines = Face.lines(line, size: size, weight: .heavy, within: wide + 20) }
            lineCache = (key, size, lines)
        }
        let size = lineCache!.size, lines = lineCache!.lines, height = size * 1.1
        g.translateBy(x: 260, y: middle + size * 0.34 - CGFloat(lines.count - 1) * height / 2)
        g.scaleBy(x: grow, y: grow * 0.95)
        for (i, l) in lines.enumerated() { draw(g, l, Face.ns(size, .heavy), color.color, x: 0, baseline: CGFloat(i) * height) }
    }

    /// A tick or a cross, standing on its baseline.
    static func tick(_ g: GraphicsContext, _ which: String, _ s: CGFloat, _ color: Color) {
        var p = Path()
        if which == "✓" { p.move(to: CGPoint(x: -s * 0.34, y: -s * 0.33)); p.addLine(to: CGPoint(x: -s * 0.08, y: -s * 0.08)); p.addLine(to: CGPoint(x: s * 0.36, y: -s * 0.62)) }
        else { p.move(to: CGPoint(x: -s * 0.28, y: -s * 0.64)); p.addLine(to: CGPoint(x: s * 0.28, y: -s * 0.08)); p.move(to: CGPoint(x: s * 0.28, y: -s * 0.64)); p.addLine(to: CGPoint(x: -s * 0.28, y: -s * 0.08)) }
        g.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: s * 0.17, lineCap: .round, lineJoin: .round))
    }

    /// A solid arrow that points right before it's turned.
    static func block(_ g0: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ angle: CGFloat, _ s: CGFloat, _ color: Color, _ outline: Color? = nil) {
        var g = g0
        g.translateBy(x: x, y: y)
        g.rotate(by: .radians(Double(angle)))
        g.scaleBy(x: s, y: s)
        var p = Path()
        p.addLines([CGPoint(x: 0, y: 0), CGPoint(x: -46, y: -46), CGPoint(x: -46, y: -19), CGPoint(x: -104, y: -19), CGPoint(x: -104, y: 19), CGPoint(x: -46, y: 19), CGPoint(x: -46, y: 46)])
        p.closeSubpath()
        if let o = outline { g.stroke(p, with: .color(o), style: StrokeStyle(lineWidth: 30, lineJoin: .round)) }
        g.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 14, lineJoin: .round))
        g.fill(p, with: .color(color))
    }

    private func drawArrow(_ g: GraphicsContext) {
        let s = S / 660 * (0.5 + 0.5 * min(1, arrow))
        if arrowSide == 0 {
            let q = place(260, 214), way: CGFloat = arrowUp ? -1 : 1, y = q.y + way * (S * 0.02 + arrowBob * S * 0.075)
            Stage.block(g, q.x + S * 0.225, y + way * S * 0.075, way * .pi / 2, s * 0.95, look.print.color)
            return
        }
        let l = place(142, 236), r = place(382, 236), h = arrowHop, back = S * (0.012 + 0.05 * (1 - arrowBob))
        let from = l.x - back, to = r.x + back, ease = h * h * (3 - 2 * h)
        Stage.block(g, from + (to - from) * ease, l.y - sin(.pi * h) * S * 0.17, .pi * ease, s * (1 + sin(.pi * h) * 0.25), look.arrow.color, look.arrowLine?.color)
    }

    // MARK: how to give the permission, shown instead of the mouse

    /// 0 to 1 through the little film, or fixed for a picture.
    var lesson: CGFloat = 0
    var icon: Image?

    private func drawLesson(_ g: GraphicsContext) {
        Lesson.draw(g, size: S, look: look, icon: icon, at: lesson, install: screen == .install)
    }
}

/// Calls back once per screen refresh.
final class FrameLoop: NSObject {
    var onFrame: ((Double) -> Void)?
    private var link: AnyObject?
    private var timer: Timer?
    private(set) var running = false

    func start(for view: NSView?) {
        guard !running else { return }
        running = true
        if #available(macOS 14.0, *), let view = view, view.window != nil {
            let l = view.displayLink(target: self, selector: #selector(tick))
            l.add(to: .main, forMode: .common)
            link = l
        } else {
            let t = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.tick() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    func stop() {
        guard running else { return }
        running = false
        if #available(macOS 14.0, *) { (link as? CADisplayLink)?.invalidate() }
        link = nil
        timer?.invalidate()
        timer = nil
    }

    @objc private func tick() { onFrame?(CACurrentMediaTime() * 1000) }
}
