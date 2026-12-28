// Lesson.swift
// Two short films drawn inside the ring: the icon going into Applications, and the switch next to Mouse Rate in the
// Input Monitoring list turning on.

import SwiftUI

enum Lesson {
    private static func ease(_ v: CGFloat) -> CGFloat { let x = clamp(v, 0, 1); return x * x * (3 - 2 * x) }
    private static func part(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { ease((t - a) / (b - a)) }

    /// `size` is the disc's diameter, `t` goes from 0 to 1.
    static func draw(_ g0: GraphicsContext, size S: CGFloat, look: Look, icon: Image?, at t: CGFloat, install: Bool) {
        var g = g0
        g.opacity = Double(1 - part(t, 0.93, 1)) * Double(0.25 + 0.75 * part(t, 0, 0.05))
        if install { folder(g, S, look, icon, t) } else { list(g, S, look, icon, t) }
    }

    private static func text(_ g: GraphicsContext, _ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: Color, _ x: CGFloat, _ y: CGFloat, _ anchor: UnitPoint = .leading) {
        g.draw(Text(verbatim: s).font(Face.font(size, weight)).foregroundColor(color), at: CGPoint(x: x, y: y), anchor: anchor)
    }

    private static func tile(_ g0: GraphicsContext, _ icon: Image?, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, lifted: CGFloat, look: Look) {
        var g = g0
        if lifted > 0.01 { g.addFilter(.shadow(color: .black.opacity(0.35 * Double(lifted)), radius: s * 0.12 * lifted, y: s * 0.08 * lifted)) }
        let r = CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s)
        if let icon = icon { g.draw(icon, in: r) } else { g.fill(Path(roundedRect: r, cornerRadius: s * 0.22, style: .continuous), with: .color(look.go.color)) }
    }

    /// The pointer that carries the icon.
    private static func hand(_ g0: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
        var g = g0
        g.translateBy(x: x, y: y)
        g.scaleBy(x: s, y: s)
        var p = Path()
        p.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 17), CGPoint(x: 4, y: 13.4), CGPoint(x: 6.7, y: 19.4), CGPoint(x: 9.4, y: 18.2), CGPoint(x: 6.8, y: 12.4), CGPoint(x: 12.2, y: 12.2)])
        p.closeSubpath()
        g.stroke(p, with: .color(.white), style: StrokeStyle(lineWidth: 2.6, lineJoin: .round))
        g.fill(p, with: .color(Look.night.color))
    }

    /// The color of a switch that's off.
    static let off = RGB(0xc9d2d3)

    private static func toggle(_ g: GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ h: CGFloat, on: CGFloat, color: Color, off: RGB = Lesson.off) {
        let w = h * 1.75, r = CGRect(x: x - w, y: y - h / 2, width: w, height: h), pill = Path(roundedRect: r, cornerRadius: h / 2), knob = h * 0.78, gap = (h - knob) / 2
        g.fill(pill, with: .color(off.color))
        var c = g
        c.opacity *= Double(on)
        c.fill(pill, with: .color(color))
        g.fill(Path(ellipseIn: CGRect(x: r.minX + gap + (w - knob - gap * 2) * on, y: y - knob / 2, width: knob, height: knob)), with: .color(.white))
    }

    // MARK: the switch in the list

    /// Mouse Rate is already in the list, because it asked macOS. The film shows which switch to turn on.
    private static func list(_ g: GraphicsContext, _ S: CGFloat, _ look: Look, _ icon: Image?, _ t: CGFloat) {
        let paper = CGRect(x: S * 0.165, y: S * 0.225, width: S * 0.67, height: S * 0.52), row = S * 0.118, x0 = paper.minX + S * 0.036, x1 = paper.maxX - S * 0.036
        let gray = RGB(0xe6ebeb).color, quiet = RGB(0xcdd6d7).color
        g.fill(Path(roundedRect: paper, cornerRadius: S * 0.036, style: .continuous), with: .color(.white))
        text(g, "Input Monitoring", S * 0.044, .heavy, Look.night.color, x0, paper.minY + S * 0.056)
        let top = paper.minY + S * 0.104
        func box(_ i: Int) -> CGRect { CGRect(x: paper.minX + S * 0.018, y: top + CGFloat(i) * (row + S * 0.012), width: paper.width - S * 0.036, height: row) }
        func other(_ i: Int, _ width: CGFloat, on: CGFloat) {
            let r = box(i), s = row * 0.6
            g.fill(Path(roundedRect: r, cornerRadius: S * 0.024, style: .continuous), with: .color(gray))
            g.fill(Path(roundedRect: CGRect(x: x0 + S * 0.006, y: r.midY - s / 2, width: s, height: s), cornerRadius: s * 0.24, style: .continuous), with: .color(quiet))
            g.fill(Path(roundedRect: CGRect(x: x0 + s + S * 0.028, y: r.midY - S * 0.011, width: width, height: S * 0.022), cornerRadius: S * 0.011), with: .color(quiet))
            toggle(g, x1, r.midY, row * 0.42, on: on, color: quiet)
        }
        other(0, S * 0.2, on: 1)
        other(2, S * 0.15, on: 1)

        // our own row, in the color that marks what to press
        let r = box(1), s = row * 0.74, reach = part(t, 0.16, 0.42), tap = part(t, 0.44, 0.48) * (1 - part(t, 0.5, 0.54))
        g.fill(Path(roundedRect: r, cornerRadius: S * 0.024, style: .continuous), with: .color(look.isMono ? RGB(0xcfcfd4).color : look.go.color))
        tile(g, icon, x0 + s / 2, r.midY, s, lifted: 0, look: look)
        text(g, "Mouse Rate", S * 0.041, .heavy, Look.night.color, x0 + s + S * 0.022, r.midY)
        toggle(g, x1, r.midY, row * 0.5, on: part(t, 0.48, 0.54), color: Color(nsColor: .controlAccentColor), off: RGB(0x98a3a5))

        let from = CGPoint(x: S * 0.6, y: S * 0.86), to = CGPoint(x: x1 - row * 0.42, y: r.midY + row * 0.04)
        hand(g, from.x + (to.x - from.x) * reach, from.y + (to.y - from.y) * reach, S / 400 * (1 - 0.14 * tap))
    }

    // MARK: into Applications

    private static func folder(_ g: GraphicsContext, _ S: CGFloat, _ look: Look, _ icon: Image?, _ t: CGFloat) {
        let w = S * 0.44, h = S * 0.33, x = S * 0.5 - w / 2, y = S * 0.42, go = part(t, 0.14, 0.44), land = part(t, 0.44, 0.52)
        let bump = sin(land * .pi) * S * 0.012, paint = look.isMono ? RGB(0x2b2b31) : look.go, front = look.isMono ? RGB(0x3a3a42) : look.goHover
        // the back of the folder, with its tab
        var back = Path()
        back.addRoundedRect(in: CGRect(x: x, y: y + bump, width: w, height: h), cornerSize: CGSize(width: S * 0.03, height: S * 0.03), style: .continuous)
        back.addRoundedRect(in: CGRect(x: x, y: y - S * 0.032 + bump, width: w * 0.42, height: S * 0.08), cornerSize: CGSize(width: S * 0.024, height: S * 0.024), style: .continuous)
        g.fill(back, with: .color(paint.color))
        // the icon drops in behind the front
        let start = CGPoint(x: S * 0.5, y: S * 0.24), end = CGPoint(x: S * 0.5, y: y + h * 0.42), big = S * 0.19
        let px = start.x, py = start.y + (end.y - start.y) * go
        tile(g, icon, px, py, big, lifted: part(t, 0.06, 0.14) * (1 - go), look: look)
        let face = CGRect(x: x, y: y + S * 0.075 + bump, width: w, height: h - S * 0.075)
        g.fill(Path(roundedRect: face, cornerRadius: S * 0.03, style: .continuous), with: .color(front.color))
        text(g, "Applications", S * 0.05, .heavy, look.isMono ? .white : look.ink.color, S * 0.5, face.midY, .center)
        if go < 1 { hand(g, px + big * 0.16, py + big * 0.16, S / 430) }
    }
}
