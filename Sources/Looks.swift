// Looks.swift
// The three color sets and the typeface. They are the same as on mouse.almostperfecttech.com, and nothing
// else in the app picks a color of its own.

import SwiftUI
import AppKit
import CoreText

struct RGB: Equatable {
    let r: UInt8, g: UInt8, b: UInt8

    init(_ hex: UInt32) {
        r = UInt8((hex >> 16) & 255); g = UInt8((hex >> 8) & 255); b = UInt8(hex & 255)
    }

    var channels: [UInt8] { [r, g, b] }
    var color: Color { Color(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1) }
    var cg: CGColor { CGColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1) }
    var ns: NSColor { NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1) }

    static let white = RGB(0xffffff)
}

struct Look: Identifiable, Equatable {
    let id: String
    let label: String
    /// What the bright color is called in the instructions, as in "It's the yellow one."
    let bright: String
    let wheelBright: String

    let desk: RGB, mat: RGB, track: RGB, soft: RGB, line: RGB, off: RGB
    let go: RGB, goHover: RGB, ink: RGB, bad: RGB, dot: RGB, trail: RGB, water: RGB

    // the disc behind the mouse, the ring round it, and the parts of the mouse that light up
    let disc: RGB, ring: RGB, ringGo: RGB, button: RGB, wheel: RGB, arrow: RGB, print: RGB
    let buttonText: RGB?     // only when the lit button is dark
    let arrowLine: RGB?      // only when the arrow needs an outline

    static let teal = Look(id: "teal", label: "Teal and yellow", bright: "yellow", wheelBright: "yellow",
                           desk: RGB(0x0d5f68), mat: RGB(0x0a4a53), track: RGB(0x07383f), soft: RGB(0xd5e8e8), line: RGB(0x5fa0a6), off: RGB(0x8fb4b8),
                           go: RGB(0xffd21f), goHover: RGB(0xffe066), ink: RGB(0x08272c), bad: RGB(0xff6a5a), dot: RGB(0x9fd3d6), trail: RGB(0x9fd3d6), water: RGB(0x6fd6ff),
                           disc: RGB(0x0a4a53), ring: RGB(0x07383f), ringGo: RGB(0xffd21f), button: RGB(0xffd21f), wheel: RGB(0xffd21f), arrow: RGB(0xffd21f), print: RGB(0x0b2a2f),
                           buttonText: nil, arrowLine: nil)

    static let blue = Look(id: "blue", label: "Blue and pink", bright: "pink", wheelBright: "pink",
                           desk: RGB(0x1f3fb5), mat: RGB(0x18338f), track: RGB(0x10246a), soft: RGB(0xd8e0fb), line: RGB(0x7f97e6), off: RGB(0x93a6e2),
                           go: RGB(0xffb3d4), goHover: RGB(0xffc9e0), ink: RGB(0x2a1020), bad: RGB(0xff5c4a), dot: RGB(0xa9bcf6), trail: RGB(0xa9bcf6), water: RGB(0x6fd6ff),
                           disc: RGB(0x18338f), ring: RGB(0x10246a), ringGo: RGB(0xffb3d4), button: RGB(0xffb3d4), wheel: RGB(0xffb3d4), arrow: RGB(0xffb3d4), print: RGB(0x0b2a2f),
                           buttonText: nil, arrowLine: nil)

    static let mono = Look(id: "bw", label: "Black and white", bright: "black", wheelBright: "white",
                           desk: RGB(0x0b0b0d), mat: RGB(0x1d1d21), track: RGB(0x33333a), soft: RGB(0xcfcfd6), line: RGB(0x7d7d87), off: RGB(0x8d8d97),
                           go: RGB(0xffffff), goHover: RGB(0xdfdfe4), ink: RGB(0x0b0b0d), bad: RGB(0xff5a4e), dot: RGB(0x85858f), trail: RGB(0xc3c3cc), water: RGB(0x8fcbe6),
                           disc: RGB(0xe4e4e8), ring: RGB(0xc6c6cd), ringGo: RGB(0x0b0b0d), button: RGB(0x141416), wheel: RGB(0xffffff), arrow: RGB(0x0b0b0d), print: RGB(0x101013),
                           buttonText: RGB(0xffffff), arrowLine: RGB(0xffffff))

    static let all = [teal, blue, mono]

    var isMono: Bool { id == "bw" }
    /// The red a fault is written in, on white.
    static let fault = RGB(0xc8372a)
    static let night = RGB(0x08272c)
}

/// Gabarito, the site's typeface (SIL Open Font License, see Resources/OFL.txt).
enum Face {
    private static var made: [String: NSFont] = [:]
    private static let family: String? = {
        guard let url = Bundle.main.url(forResource: "Gabarito", withExtension: "woff2") else { return nil }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return NSFontManager.shared.availableMembers(ofFontFamily: "Gabarito") == nil ? nil : "Gabarito"
    }()

    static func ns(_ size: CGFloat, _ weight: NSFont.Weight = .medium) -> NSFont {
        let key = "\(size)|\(weight.rawValue)"
        if let f = made[key] { return f }
        var font: NSFont?
        if let family = family {
            let d = NSFontDescriptor(fontAttributes: [
                .family: family,
                .traits: [NSFontDescriptor.TraitKey.weight: weight.rawValue],
                .featureSettings: [[NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
                                    NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector]],
            ])
            font = NSFont(descriptor: d, size: size)
        }
        let f = font ?? NSFont.systemFont(ofSize: size, weight: weight)
        if made.count > 400 { made.removeAll() }
        made[key] = f
        return f
    }

    static func font(_ size: CGFloat, _ weight: NSFont.Weight = .medium) -> Font { Font(ns(size, weight) as CTFont) }

    static func width(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .medium) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: ns(size, weight)]).width
    }

    /// As few lines as fit, as even as they can be, so no word is left alone on the last one.
    static func lines(_ text: String, size: CGFloat, weight: NSFont.Weight = .medium, within max: CGFloat) -> [String] {
        let words = text.split(separator: " ").map(String.init)
        guard words.count > 1 else { return [text] }
        var known: [Int: CGFloat] = [:]
        func wide(_ a: Int, _ b: Int) -> CGFloat {
            let key = a * 1000 + b
            if let w = known[key] { return w }
            let w = width(words[a..<b].joined(separator: " "), size, weight)
            known[key] = w
            return w
        }
        var count = 1, from = 0
        for i in 1...words.count where i - from > 1 && wide(from, i) > max { count += 1; from = i - 1 }
        var best: [Int] = [words.count], low = CGFloat.greatestFiniteMagnitude
        func split(_ from: Int, _ left: Int, _ cost: CGFloat, _ cuts: [Int]) {
            if cost >= low { return }
            if left == 1 {
                let w = wide(from, words.count)
                if w > max && from < words.count - 1 { return }
                let c = cost + (max - w) * (max - w)
                if c < low { low = c; best = cuts + [words.count] }
                return
            }
            guard from + 1 <= words.count - left + 1 else { return }
            for i in (from + 1)...(words.count - left + 1) {
                let w = wide(from, i)
                if w > max && i > from + 1 { break }
                split(i, left - 1, cost + (max - w) * (max - w), cuts + [i])
            }
        }
        split(0, count, 0, [])
        var out: [String] = [], p = 0
        for q in best { out.append(words[p..<q].joined(separator: " ")); p = q }
        return out
    }
}

func clamp<T: Comparable>(_ v: T, _ low: T, _ high: T) -> T { min(max(v, low), high) }

/// 1000 as 1,000, the way the site writes it in every country.
func grouped(_ n: Int) -> String {
    var s = String(abs(n)), out = ""
    while s.count > 3 { out = "," + s.suffix(3) + out; s = String(s.dropLast(3)) }
    return (n < 0 ? "-" : "") + s + out
}
