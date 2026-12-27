// Art.swift
// The mouse on the screen. It was rendered once, in plain white plastic, with every button also pressed and the
// wheel in 8 positions (Resources/mouse). This file colors it for the look that is on, the same way the website does.

import SwiftUI
import AppKit
import ImageIO

/// A picture at three sizes, so a small mouse is as sharp as a big one.
struct Pic {
    private let sizes: [Image]
    let full: CGImage

    init(_ image: CGImage) {
        full = image
        var list = [Image(decorative: image, scale: 1).interpolation(.high)], last = image
        for _ in 0..<2 {
            let c = Art.canvas(max(1, last.width / 2), max(1, last.height / 2))
            c.interpolationQuality = .high
            c.draw(last, in: CGRect(x: 0, y: 0, width: c.width, height: c.height))
            last = c.makeImage()!
            list.append(Image(decorative: last, scale: 1).interpolation(.high))
        }
        sizes = list
    }

    /// `need` is how many screen pixels one pixel of the full picture covers.
    func image(_ need: CGFloat) -> Image { need < 0.3 ? sizes[2] : need < 0.6 ? sizes[1] : sizes[0] }
}

final class Art {
    /// The picture has 4 pixels a unit and covers this part of a 520 x 740 frame. Every position in the app uses these units.
    static let pixels: CGFloat = 4
    static let frame = CGRect(x: 40, y: 110, width: 460, height: 630)
    static let wheelBox = CGRect(x: 226, y: 166, width: 68, height: 96)

    enum Key: Int, CaseIterable { case left, right, forward, back }

    final class Part {
        let cut: Pic          // the spot the pressed part replaces, with a soft edge
        let down: Pic         // the part, pressed
        let lit: Pic          // the part in the bright color
        let litDown: Pic
        lazy var bad = Pic(red(false))      // the part in red. Most mice never need it
        lazy var badDown = Pic(red(true))
        private let red: (_ pressed: Bool) -> CGImage

        init(cut: Pic, down: Pic, lit: Pic, litDown: Pic, red: @escaping (Bool) -> CGImage) {
            self.cut = cut; self.down = down; self.lit = lit; self.litDown = litDown; self.red = red
        }
    }

    static func box(_ key: Key) -> CGRect {
        switch key {
        case .left: return CGRect(x: 130, y: 146, width: 170, height: 240)
        case .right: return CGRect(x: 220, y: 146, width: 190, height: 240)
        case .forward: return CGRect(x: 120, y: 290, width: 44, height: 84)
        case .back: return CGRect(x: 108, y: 360, width: 52, height: 96)
        }
    }

    let look: Look
    let base: Pic
    let parts: [Key: Part]
    let wheel: [Pic]          // as it is
    let wheelLit: [Pic]       // in the bright color
    let wheelBad: Pic

    // MARK: coloring

    init(look: Look, files: Files) {
        self.look = look
        let whole = Art.frame
        let bounce = Art.bounce(files.lit, look.disc)

        // the mouse itself
        let c = Art.canvas(files.base.width, files.base.height)
        c.draw(files.base, in: CGRect(x: 0, y: 0, width: c.width, height: c.height))
        Art.shade(c, bounce, whole)
        Art.lamp(c, look.go)
        let plain = c.makeImage()!
        base = Pic(plain)

        // the buttons
        var made: [Key: Part] = [:]
        for key in Key.allCases {
            let box = Art.box(key), side = files.pressed[key]!, mask = files.masks[key]!
            let up = Art.crop(plain, box)
            let k = Art.canvas(up.width, up.height)
            k.draw(side, in: CGRect(x: 0, y: 0, width: k.width, height: k.height))
            Art.shade(k, bounce, box)
            let down = k.makeImage()!
            let soft = Art.feather(key, k.width, k.height)
            let main = key == .left || key == .right
            let upMask = main ? Art.crop(files.maskUp, box) : mask
            let channel = key == .right ? 1 : 0
            made[key] = Part(cut: Pic(Art.fill(soft, k.width, k.height)),
                             down: Pic(Art.through(down, soft)),
                             lit: Pic(Art.tint(up, upMask, channel, look.button)),
                             litDown: Pic(Art.tint(down, mask, channel, look.button)),
                             red: { $0 ? Art.tint(down, mask, channel, look.bad) : Art.tint(up, upMask, channel, look.bad) })
        }
        parts = made

        // the wheel, 8 positions side by side in one file
        let zone = Art.wheelMask(Art.crop(files.maskUp, Art.wheelBox))
        func frames(_ strip: CGImage, _ color: RGB?) -> [CGImage] {
            (0..<8).map { i in
                let w = strip.width / 8
                let one = strip.cropping(to: CGRect(x: i * w, y: 0, width: w, height: strip.height))!
                return Art.through(color == nil ? one : Art.recolor(one, color!), zone)
            }
        }
        wheel = frames(files.wheelDark, nil).map(Pic.init)
        wheelLit = frames(files.wheelBright, look.wheel).map(Pic.init)
        wheelBad = Pic(frames(files.wheelBright, look.bad)[0])
    }

    // MARK: files

    struct Files {
        let base, lit, maskUp, wheelDark, wheelBright: CGImage
        let pressed: [Key: CGImage], masks: [Key: CGImage]

        init?(_ folder: URL?) {
            func read(_ name: String) -> CGImage? {
                guard let url = folder?.appendingPathComponent(name + ".webp"),
                      let s = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                return CGImageSourceCreateImageAtIndex(s, 0, nil)
            }
            guard let base = read("base"), let lit = read("lit"), let up = read("mUp"), let wd = read("wd"), let wy = read("wy"),
                  let l = read("left"), let r = read("right"), let f = read("sf"), let b = read("sb"),
                  let ml = read("mLeft"), let mr = read("mRight"), let mf = read("mF"), let mb = read("mB") else { return nil }
            self.base = base; self.lit = lit; maskUp = up; wheelDark = wd; wheelBright = wy
            pressed = [.left: l, .right: r, .forward: f, .back: b]
            masks = [.left: ml, .right: mr, .forward: mf, .back: mb]
        }
    }

    // MARK: pixels

    static func canvas(_ w: Int, _ h: Int) -> CGContext {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    private static func crop(_ image: CGImage, _ box: CGRect) -> CGImage {
        image.cropping(to: CGRect(x: (box.minX - frame.minX) * pixels, y: (box.minY - frame.minY) * pixels,
                                  width: box.width * pixels, height: box.height * pixels))!
    }

    /// Draws a picture and hands its bytes over: red, green, blue, alpha, with the colors already multiplied by alpha.
    private static func edit(_ image: CGImage, _ change: (UnsafeMutablePointer<UInt8>, Int) -> Void) -> CGImage {
        let c = canvas(image.width, image.height)
        c.draw(image, in: CGRect(x: 0, y: 0, width: c.width, height: c.height))
        change(c.data!.assumingMemoryBound(to: UInt8.self), c.width * c.height)
        return c.makeImage()!
    }

    private static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    private static func gamma(_ v: Double) -> Double { v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }
    private static func table(_ f: (Double) -> Double) -> [UInt8] { (0..<256).map { UInt8(clamp((255 * f(Double($0) / 255)).rounded(), 0, 255)) } }

    /// Light that comes back up from the page, so the lower edges of the mouse pick up the page's color.
    private static func bounce(_ lit: CGImage, _ floor: RGB) -> CGImage {
        let t = floor.channels.map { ch -> [UInt8] in
            let c = min(1, linear(Double(ch) / 255) / 0.78)
            return table { pow(1 - $0 * (1 - c), 0.47) }
        }
        return edit(lit) { p, n in
            for i in 0..<n {
                let o = i * 4, a = Int(p[o + 3])
                if a == 0 { continue }
                let v = min(255, Int(p[o]) * 255 / a)
                for k in 0..<3 { p[o + k] = UInt8(Int(t[k][v]) * a / 255) }
            }
        }
    }

    /// Multiplies that light onto a picture, but only where the picture has something.
    private static func shade(_ c: CGContext, _ map: CGImage, _ box: CGRect) {
        let s = CGFloat(map.width) / frame.width, all = CGRect(x: 0, y: 0, width: c.width, height: c.height)
        let part = map.cropping(to: CGRect(x: (box.minX - frame.minX) * s, y: (box.minY - frame.minY) * s, width: box.width * s, height: box.height * s))!
        let m = canvas(c.width, c.height)
        m.interpolationQuality = .high
        m.draw(part, in: all)
        m.setBlendMode(.destinationIn)
        m.draw(c.makeImage()!, in: all)
        c.saveGState()
        c.setBlendMode(.multiply)
        c.draw(m.makeImage()!, in: all)
        c.restoreGState()
    }

    /// The little light behind the wheel is lit in the look's bright color.
    private static func lamp(_ c: CGContext, _ color: RGB) {
        c.saveGState()
        c.translateBy(x: 0, y: CGFloat(c.height))
        c.scaleBy(x: pixels, y: -pixels)
        c.translateBy(x: -frame.minX, y: -frame.minY)
        func pill(_ w: CGFloat, _ h: CGFloat, _ y: CGFloat) {
            c.addPath(CGPath(roundedRect: CGRect(x: 260 - w / 2, y: y - h / 2, width: w, height: h), cornerWidth: w / 2, cornerHeight: w / 2, transform: nil))
            c.fillPath()
        }
        c.setShadow(offset: .zero, blur: 7 * pixels, color: color.cg)
        c.setFillColor(color.cg)
        pill(3.8, 7, 310.4)
        pill(3.8, 7, 310.4)
        c.setShadow(offset: .zero, blur: 0, color: nil)
        c.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.55))
        pill(1.7, 4.2, 310)
        c.restoreGState()
    }

    /// The white plastic, as if it had been molded in another color. The mask says where.
    private static func tint(_ image: CGImage, _ mask: CGImage, _ channel: Int, _ color: RGB) -> CGImage {
        let t = color.channels.map { ch -> [UInt8] in
            let q = linear(Double(ch) / 255)
            return table { v in
                let light = linear(v) / 0.86
                return gamma(min(1, pow(light, 0.72) * q + (q < 0.02 ? 0.07 * pow(light, 6) : 0)))   // black plastic keeps its shine
            }
        }
        let m = canvas(image.width, image.height)
        m.draw(mask, in: CGRect(x: 0, y: 0, width: m.width, height: m.height))
        let where_ = m.data!.assumingMemoryBound(to: UInt8.self)
        return edit(image) { p, n in
            for i in 0..<n {
                let o = i * 4, a = Int(p[o + 3]), keep = Int(where_[o + channel])
                if keep == 0 || a == 0 { p[o] = 0; p[o + 1] = 0; p[o + 2] = 0; p[o + 3] = 0; continue }
                for k in 0..<3 { p[o + k] = UInt8(Int(t[k][min(255, Int(p[o + k]) * 255 / a)]) * keep / 255) }
                p[o + 3] = UInt8(keep)
            }
        }
    }

    /// The wheel was photographed in one bright color. This keeps its light and shade and changes the color.
    private static func recolor(_ image: CGImage, _ color: RGB) -> CGImage {
        let t = color.channels.map { ch -> [UInt8] in let q = linear(Double(ch) / 255); return table { gamma(min(1, linear($0) * q)) } }
        return edit(image) { p, n in
            for i in 0..<n { let o = i * 4, v = Int(p[o]); for k in 0..<3 { p[o + k] = t[k][v] } }
        }
    }

    /// How much of a pressed part to use at every pixel: all of it in the middle, less towards the edges, so there is no seam.
    private static func feather(_ key: Key, _ w: Int, _ h: Int) -> [UInt8] {
        let across: [(Double, Double)]
        switch key {
        case .left: across = [(0, 0), (0.04, 1), (109 / 170.0, 1), (115 / 170.0, 0)]
        case .right: across = [(55 / 190.0, 0), (61 / 190.0, 1), (164 / 190.0, 1), (1, 0)]
        default: across = [(0, 0), (0.1, 1), (0.94, 1), (1, 0)]
        }
        let along: [(Double, Double)] = [(0, 0), (0.03, 1), (0.94, 1), (1, 0)]
        func ramp(_ stops: [(Double, Double)], _ n: Int) -> [Double] {
            (0..<n).map { i in
                let x = (Double(i) + 0.5) / Double(n)
                if x <= stops[0].0 { return stops[0].1 }
                for j in 1..<stops.count where x <= stops[j].0 {
                    let (a, b) = (stops[j - 1], stops[j])
                    return a.1 + (b.1 - a.1) * (x - a.0) / max(1e-9, b.0 - a.0)
                }
                return stops[stops.count - 1].1
            }
        }
        let gx = ramp(across, w), gy = ramp(along, h)
        var out = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w { out[y * w + x] = UInt8((gx[x] * gy[y] * 255).rounded()) } }
        return out
    }

    /// Where the wheel is: the blue areas of the mask.
    private static func wheelMask(_ mask: CGImage) -> [UInt8] {
        var out: [UInt8] = []
        _ = edit(mask) { p, n in out = (0..<n).map { i in UInt8(max(0, Int(p[i * 4 + 2]) - Int(max(p[i * 4], p[i * 4 + 1])))) } }
        return out
    }

    private static func through(_ image: CGImage, _ mask: [UInt8]) -> CGImage {
        edit(image) { p, n in for i in 0..<n { let m = Int(mask[i]); for k in 0..<4 { p[i * 4 + k] = UInt8(Int(p[i * 4 + k]) * m / 255) } } }
    }

    private static func fill(_ mask: [UInt8], _ w: Int, _ h: Int) -> CGImage {
        let c = canvas(w, h), p = c.data!.assumingMemoryBound(to: UInt8.self)
        for i in 0..<(w * h) { p[i * 4] = 0; p[i * 4 + 1] = 0; p[i * 4 + 2] = 0; p[i * 4 + 3] = mask[i] }
        return c.makeImage()!
    }
}
