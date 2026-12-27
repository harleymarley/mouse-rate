// Report.swift
// "Save as image": the results as a picture, 1080 x 1350, the size phones, Reddit and X show best.
// It is drawn on this Mac. Nothing is uploaded.

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ReportView: View {
    let look: Look, art: Art?, stage: Stage
    let head: [String], tiles: [Flow.Tile], mark: String, bad: Bool

    var body: some View {
        Canvas { g, _ in draw(g) }.frame(width: 1080, height: 1350)
    }

    private func draw(_ g: GraphicsContext) {
        let W: CGFloat = 1080, M: CGFloat = 72
        g.fill(Path(CGRect(x: 0, y: 0, width: W, height: 1350)), with: .color(look.desk.color))
        func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: Color, _ x: CGFloat, _ baseline: CGFloat, _ align: CGFloat = 0, _ c: GraphicsContext? = nil) {
            let t = g.resolve(Text(verbatim: s).font(Face.font(size, weight)).foregroundColor(color)), room = CGSize(width: 9999, height: 9999), m = t.measure(in: room)
            (c ?? g).draw(t, at: CGPoint(x: x - m.width * align, y: baseline - t.firstBaseline(in: room)), anchor: .topLeading)
        }
        var x = M
        if let logo = Brand.logo { g.draw(logo, in: CGRect(x: M, y: 58, width: 78 * 542 / 480, height: 78)); x += 78 * 542 / 480 + 24 }
        text("Almost Perfect Tech", 34, .bold, .white, x, 109)
        var s: CGFloat = 122
        while s > 60 && head.map({ Face.width($0, s, .heavy) }).max() ?? 0 > W - 2 * M { s -= 4 }
        for (i, h) in head.enumerated() { text(h, s, .heavy, .white, M - 4, 282 + CGFloat(i) * (s + 4)) }

        let c = CGPoint(x: W / 2, y: 752), r: CGFloat = 296
        func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
        g.fill(circle(r + 12), with: .color(look.disc.color))
        g.stroke(circle(r - 12), with: .color(look.ringGo.color), lineWidth: 24)
        if let art = art {
            g.drawLayer { layer in
                var m = layer
                m.translateBy(x: c.x, y: c.y + 4)
                m.scaleBy(x: 1.06, y: 1.06)
                m.translateBy(x: -260, y: -404)
                stage.drawPicture(m, art, need: 1.06 / Art.pixels)
                m.blendMode = .multiply
                let ink = bad ? Look.fault.color : look.print.color
                m.translateBy(x: 260, y: 486 + 190 * 0.36)
                if mark == "✓" || mark == "✕" { Stage.tick(m, mark, 190, ink) } else { text(mark, 190, .heavy, ink, 0, 0, 0.5, m) }
            }
        }

        let n = CGFloat(max(1, tiles.count)), gap: CGFloat = 14, w = (W - 2 * M - gap * (n - 1)) / n, y: CGFloat = 1080
        for (i, t) in tiles.enumerated() {
            let bx = M + CGFloat(i) * (w + gap), mid = bx + w / 2, ink = t.wrong ? Look.night.color : Color.white, bright = t.wrong ? Look.fault.color : look.go.color
            g.fill(Path(roundedRect: CGRect(x: bx, y: y, width: w, height: 158), cornerRadius: 22, style: .continuous), with: .color(t.wrong ? .white : look.mat.color))
            if t.big == "✓" || t.big == "✕" { var k = g; k.translateBy(x: mid, y: y + 72); Stage.tick(k, t.big, 62, bright) }
            else {
                let s = t.unit.isEmpty ? t.big : t.big + " " + t.unit
                var z: CGFloat = 56
                while z > 24 && Face.width(s, z, .heavy) > w - 20 { z -= 2 }
                text(s, z, .heavy, bright, mid, y + 74, 0.5)
            }
            text(t.part, 29, .heavy, ink, mid, y + 112, 0.5)
            text(t.how, 25, .medium, t.wrong ? ink : look.soft.color, mid, y + 141, 0.5)
        }
        text("Is yours any good?", 34, .heavy, .white, M, 1304)
        text("mouse.almostperfecttech.com", 31, .semibold, .white, W - M, 1304, 1)
    }
}

enum Report {
    @MainActor static func picture(_ flow: Flow) -> Data? {
        let view = ReportView(look: flow.look, art: flow.stage.art, stage: flow.stage, head: flow.stage.headline, tiles: flow.tiles, mark: flow.mark, bad: flow.markColor != nil)
        let r = ImageRenderer(content: view)
        r.scale = 1
        return r.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
    }

    /// Asks where to put the picture. Returns true when it was saved.
    static func save(_ flow: Flow) -> Bool {
        guard let png = MainActor.assumeIsolated({ picture(flow) }) else { return false }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType.png]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "Mouse report.png"
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        do { try png.write(to: url); return true } catch { NSAlert(error: error).runModal(); return false }
    }
}
