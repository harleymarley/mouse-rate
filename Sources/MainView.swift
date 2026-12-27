// MainView.swift
// The window: words on the left, the mouse on the right, the four steps along the bottom.

import SwiftUI
import AppKit

/// Every size follows from the window, the same way it does on the website.
struct Sizes {
    let w: CGFloat, h: CGFloat
    init(_ s: CGSize) { w = s.width; h = s.height }

    var side: CGFloat { clamp(w * 0.038, 24, 72) }
    var disc: CGFloat { min(h * 0.72, w * 0.43).rounded() }
    var gap: CGFloat { clamp(w * 0.03, 20, 60) }
    var column: CGFloat { max(200, w - side * 2 - disc - gap) }
    var head: CGFloat { clamp(min(w * 0.064, h * 0.118), 40, 150) }
    var body: CGFloat { clamp(w * 0.017, 21, 30) }
    var small: CGFloat { clamp(w * 0.0125, 17, 21) }
    var label: CGFloat { clamp(w * 0.014, 19, 24) }
    var link: CGFloat { clamp(w * 0.015, 20, 25) }
    var button: CGFloat { h <= 780 ? 24 : clamp(w * 0.02, 24, 34) }
}

struct MainView: View {
    @ObservedObject var flow: Flow

    var body: some View {
        GeometryReader { geo in
            let z = Sizes(geo.size)
            ZStack(alignment: .topLeading) {
                flow.look.desk.color
                Capture(flow: flow)
                TrailView(stage: flow.stage, pulse: flow.stage.trailPulse).allowsHitTesting(false)
                MainContent(flow: flow, z: z)
                WaterView(stage: flow.stage, pulse: flow.stage.waterPulse).allowsHitTesting(false)
            }
            .coordinateSpace(name: "window")
            .onAppear { flow.stage.size = geo.size; flow.stage.S = z.disc }
            .onChange(of: geo.size) { s in flow.stage.size = s; flow.stage.S = Sizes(s).disc; flow.stage.wake() }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }
}

/// Everything but the event view, so it can also be drawn into a picture.
struct MainContent: View {
    @ObservedObject var flow: Flow
    let z: Sizes

    var body: some View {
        VStack(spacing: 0) {
            TopBar(flow: flow)
            HStack(alignment: .center, spacing: z.gap) {
                ViewThatFits(in: .vertical) {
                    Words(flow: flow, z: z, scale: 1)
                    Words(flow: flow, z: z, scale: 0.86)
                    Words(flow: flow, z: z, scale: 0.74)
                    Words(flow: flow, z: z, scale: 0.62)
                    Words(flow: flow, z: z, scale: 0.55)
                }
                .frame(width: z.column, alignment: .leading)
                DiscView(flow: flow, stage: flow.stage, pulse: flow.stage.stagePulse, S: z.disc)
            }
            .frame(maxHeight: .infinity)
            BottomBar(flow: flow, z: z)
        }
        .padding(.horizontal, z.side)
        .padding(.top, 40)
        .padding(.bottom, clamp(z.h * 0.034, 18, 38))
    }
}

// MARK: - top and bottom

struct TopBar: View {
    @ObservedObject var flow: Flow

    var body: some View {
        HStack(spacing: 14) {
            Button(action: { if let u = URL(string: AppConfig.channelURL) { NSWorkspace.shared.open(u) } }) {
                HStack(spacing: 13) {
                    if let logo = Brand.logo { logo.resizable().aspectRatio(contentMode: .fit).frame(height: 38) }
                    Text("Mouse Rate").font(Face.font(22, .bold)).foregroundColor(.white)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Almost Perfect Tech on YouTube")
            Spacer()
            HStack(spacing: 11) {
                ForEach(Look.all) { l in
                    Button(action: { flow.choose(l) }) { Swatch(look: l, on: l == flow.look, ring: flow.look.track) }
                        .buttonStyle(.plain).help(l.label).accessibilityLabel(l.label).accessibilityAddTraits(l == flow.look ? .isSelected : [])
                }
            }
            CheekySwitch(on: $flow.cheeky, look: flow.look).padding(.leading, 20)
        }
        .frame(height: 44)
    }
}

enum Brand {
    static let logo: Image? = {
        guard let url = Bundle.main.url(forResource: "logo", withExtension: "png"), let i = NSImage(contentsOf: url) else { return nil }
        return Image(nsImage: i)
    }()

    /// The app's own icon, straight from its file.
    static let iconFile: NSImage? = Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap { NSImage(contentsOf: $0) }
    static let icon: Image? = {
        let sizes = iconFile?.representations.compactMap { ($0 as? NSBitmapImageRep)?.cgImage } ?? []
        let best = sizes.filter { $0.width >= 256 }.min { $0.width < $1.width } ?? sizes.max { $0.width < $1.width } ?? iconFile?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        return best.map { Image(decorative: $0, scale: 1).interpolation(.high) }
    }()
}

/// A dot in a look's two colors.
struct Swatch: View {
    let look: Look, on: Bool, ring: RGB
    var body: some View {
        ZStack {
            Circle().fill(on ? Color.white : ring.color)
            HStack(spacing: 0) { look.desk.color; look.go.color }.frame(width: 28, height: 28).clipShape(Circle())
        }
        .frame(width: 35, height: 35)
        .contentShape(Circle())
    }
}

struct CheekySwitch: View {
    @Binding var on: Bool
    let look: Look
    var body: some View {
        Button(action: { withAnimation(.spring(response: 0.28, dampingFraction: 0.68)) { on.toggle() } }) {
            HStack(spacing: 13) {
                Text("Cheeky mode").font(Face.font(20, .semibold)).foregroundColor(.white)
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule().fill(look.track.color)
                    Circle().fill(on ? look.go.color : look.off.color).padding(4)
                }
                .frame(width: 56, height: 31)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Cheeky mode")
        .accessibilityValue(on ? "on" : "off")
    }
}

struct BottomBar: View {
    @ObservedObject var flow: Flow
    let z: Sizes

    private var stepsShown: Bool { ![.end, .install, .allow].contains(flow.screen) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 40) {
            HStack(spacing: 14) { ForEach(Flow.Step.allCases, id: \.self) { step($0) } }
                .frame(maxWidth: 900)
                .opacity(stepsShown ? 1 : 0)
                .allowsHitTesting(false)
            Spacer(minLength: 0)
            if flow.canSkip { LinkButton(title: "Skip this", size: z.link, look: flow.look) { flow.skip() } }
            else if flow.screen == .start || flow.screen == .end { LinkButton(title: "See the leaderboard", size: z.link, look: flow.look) { flow.seeLeaderboard() } }
        }
        .frame(height: z.label * 1.25 + 24, alignment: .bottom)
    }

    private func step(_ s: Flow.Step) -> some View {
        let on = flow.step == s, result = flow.results[s], f: CGFloat = result != nil ? 1 : on ? flow.filled : 0
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: z.label * 0.45) {
                Text(s.name).font(Face.font(z.label, on ? .heavy : .semibold)).foregroundColor(on || result != nil ? .white : flow.look.soft.color)
                if let r = result { Text(r).font(Face.font(z.label)).foregroundColor(flow.look.soft.color) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(flow.look.track.color)
                    if f > 0.01 { Capsule().fill(flow.look.go.color).frame(width: max(12, g.size.width * f)) }
                }
                .animation(.easeOut(duration: 0.2), value: f)
            }
            .frame(height: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.name)
        .accessibilityValue(result ?? (on ? "now" : "not yet"))
    }
}

// MARK: - the words

struct Words: View {
    @ObservedObject var flow: Flow
    let z: Sizes
    let scale: CGFloat

    private var wide: CGFloat { z.column }
    private var body_: CGFloat { max(19, z.body * min(1, scale * 1.08)) }
    /// The headline fits the column, whatever it says.
    private var head: CGFloat {
        let size = z.head * scale, w = Stage.headWidth(flow.stage.headline, size)
        return w > wide ? size * wide / w : size
    }
    private var tight: Bool { z.h <= 780 || scale < 1 }
    /// In a small window the gaps get smaller along with the words.
    private func gap(_ v: CGFloat) -> CGFloat { scale < 0.7 ? v * 0.66 : v }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HeadlineView(stage: flow.stage, pulse: flow.stage.headPulse, size: head, width: wide, lines: flow.stage.headline)
            if !flow.text.isEmpty { paragraph(flow.text, body_, .white, .medium).padding(.top, gap(clamp(z.h * 0.026, 12, 28))) }
            if flow.screen == .move && flow.live > 0 { live }
            if flow.meter != nil { meter.padding(.top, tight ? 62 : clamp(z.h * 0.1, 66, 100)) }
            if !flow.tiles.isEmpty { tiles.padding(.top, gap(tight ? 20 : clamp(z.h * 0.04, 22, 42))) }
            if !flow.actions.isEmpty { buttons.padding(.top, gap(tight ? 24 : clamp(z.h * 0.04, 24, 44))) }
            if flow.screen == .start { MiceNote(mice: flow.mice, look: flow.look, size: z.small, wide: wide).padding(.top, 22) }
            if !flow.fine.isEmpty { paragraph(flow.fine, z.small, flow.look.soft.color, .medium).padding(.top, 22) }
        }
        .frame(width: wide, alignment: .leading)
        .padding(.vertical, 8)
    }

    private func paragraph(_ t: String, _ size: CGFloat, _ color: Color, _ weight: NSFont.Weight) -> some View {
        Text(Face.lines(t, size: size, weight: weight, within: min(wide, size * 25)).joined(separator: "\n"))
            .font(Face.font(size, weight)).foregroundColor(color).lineSpacing(size * 0.14)
            .fixedSize().allowsHitTesting(false).accessibilityLabel(t)
    }

    // the live number, and what it means
    private var live: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: head * 0.2) {
                Text(grouped(flow.live)).font(Face.font(head * 1.5, .heavy)).tracking(-head * 0.05)
                Text("Hz").font(Face.font(head * 0.64, .heavy))
            }
            .foregroundColor(flow.look.go.color)
            paragraph("Every dot is your mouse telling the computer where it is. That’s \(grouped(flow.live)) a second.", max(19, body_ * 0.9), .white, .medium)
        }
        .padding(.top, clamp(z.h * 0.02, 8, 26))
        .allowsHitTesting(false)
    }

    // the scale, with the person's own box lit
    private var meter: some View {
        HStack(spacing: 8) {
            ForEach(Tier.allCases, id: \.self) { t in
                let on = flow.meter == t.rawValue
                VStack(spacing: 3) {
                    Text(t.name).font(Face.font(clamp(z.w * 0.0155, 17, 27), .bold))
                    Text(t.mark).font(Face.font(clamp(z.w * 0.0132, 16, 23))).foregroundColor(on ? flow.look.ink.color : flow.look.soft.color)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundColor(on ? flow.look.ink.color : .white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, clamp(z.h * 0.019, 11, 20)).padding(.horizontal, 3)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? flow.look.go.color : flow.look.mat.color))
                .scaleEffect(on ? 1.05 : 1)
                .overlay(alignment: .top) {
                    Color.clear.frame(width: 1, height: 1).overlay(alignment: .bottom) {
                        if on && !flow.meterTag.isEmpty { Tag(text: flow.meterTag, size: clamp(z.w * 0.016, 19, 27)).padding(.bottom, 14) }
                    }
                }
                .zIndex(on ? 1 : 0)
            }
        }
        .frame(maxWidth: 800)
        .animation(.easeOut(duration: 0.14), value: flow.meter)
        .animation(.spring(response: 0.38, dampingFraction: 0.6), value: flow.meterTag)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The scale goes from slow to overkill. Yours is \(flow.meter.map { Tier.allCases[$0].name } ?? "").")
    }

    private var tiles: some View {
        let n = flow.tiles.count, room = min(wide, n >= 4 ? 880 : n == 3 ? 650 : n == 2 ? 440 : 230) - CGFloat(n - 1) * 10
        let part = room / (n >= 4 ? 4.32 : CGFloat(max(1, n))), need = flow.tiles.map { TileView.need($0, z) }
        var width = flow.tiles.map { n >= 4 && $0.id == 0 ? part * 1.32 : part }
        // a box whose words don't fit takes some room from the ones that have it to spare
        for i in width.indices where need[i] > width[i] {
            for j in width.indices.sorted(by: { width[$0] - need[$0] > width[$1] - need[$1] }) where need[i] > width[i] && width[j] > need[j] {
                let some = min(need[i] - width[i], width[j] - need[j])
                width[i] += some
                width[j] -= some
            }
        }
        return HStack(spacing: 10) {
            ForEach(Array(flow.tiles.enumerated()), id: \.element.id) { i, t in TileView(tile: t, look: flow.look, z: z, order: t.id).frame(width: width[i]) }
        }
        .allowsHitTesting(false)
    }

    private var buttons: some View {
        let big = flow.actions.filter { $0.kind == .main || $0.kind == .second }, small = flow.actions.filter { $0.kind == .link || $0.kind == .tip }
        var size = big.count > 1 ? min(z.button, 27) : z.button
        // two big buttons stay next to each other
        while big.count > 1 && size > 19 && big.map({ Face.width($0.title, size, .heavy) + size * 2.3 }).reduce(18, +) > wide { size -= 0.5 }
        return Rows(spacing: 18, lineSpacing: gap(18)) {
            ForEach(big) { a in BigButton(title: a.title, size: size, look: flow.look, second: a.kind == .second) { if flow.ready { a.run() } }.keyboardShortcut(a.kind == .main ? .defaultAction : nil) }
            HStack(spacing: 26) { ForEach(small) { a in LinkButton(title: a.title, size: small.count > 2 ? min(z.link, 22) : z.link, look: flow.look, bright: a.kind == .tip) { if flow.ready { a.run() } } } }
        }
    }
}

/// The white label that points at the person's box.
struct Tag: View {
    let text: String, size: CGFloat
    var body: some View {
        Text(text).font(Face.font(size, .heavy)).foregroundColor(Look.night.color).fixedSize()
            .padding(.horizontal, size * 0.7).padding(.vertical, size * 0.36)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white))
            .overlay(alignment: .bottom) {
                Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 22, y: 0)); p.addLine(to: CGPoint(x: 11, y: 11)); p.closeSubpath() }.fill(.white).frame(width: 22, height: 11).offset(y: 10)
            }
            .transition(.scale(scale: 0.8, anchor: .bottom).combined(with: .opacity).combined(with: .offset(y: -20)))
    }
}

struct TileView: View {
    let tile: Flow.Tile, look: Look, z: Sizes, order: Int
    @StateObject private var shown = Flag()

    private static func sizes(_ z: Sizes) -> (big: CGFloat, part: CGFloat, how: CGFloat) { (clamp(z.w * 0.039, 34, 72), clamp(z.w * 0.0148, 18, 27), clamp(z.w * 0.0133, 17, 24)) }

    /// How wide the box has to be for its words.
    static func need(_ t: Flow.Tile, _ z: Sizes) -> CGFloat {
        let s = sizes(z), sign = t.big == "✓" || t.big == "✕"
        let big = sign ? s.big * 1.1 : Face.width(t.big, s.big, .heavy) + (t.unit.isEmpty ? 0 : Face.width(t.unit, s.big * 0.42, .heavy) + s.big * 0.1)
        return max(big, Face.width(t.part, s.part, .heavy), Face.width(t.how, s.how)) + 22
    }

    var body: some View {
        let (bigSize, partSize, howSize) = TileView.sizes(z), wrong = tile.wrong, mark = wrong ? Look.fault.color : look.go.color
        VStack(spacing: 0) {
            Group {
                if tile.big == "✓" || tile.big == "✕" {
                    Canvas { g, s in
                        var c = g
                        c.translateBy(x: s.width / 2, y: s.height * 0.92)
                        Stage.tick(c, tile.big, s.height * 1.18, mark)
                    }
                    .frame(width: bigSize * 1.1, height: bigSize * 0.84)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: bigSize * 0.1) {
                        Text(tile.big).font(Face.font(bigSize, .heavy)).tracking(-bigSize * 0.035)
                        if !tile.unit.isEmpty { Text(tile.unit).font(Face.font(bigSize * 0.42, .heavy)) }
                    }
                    .foregroundColor(mark).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .frame(height: bigSize)
            Text(tile.part).font(Face.font(partSize, .heavy)).foregroundColor(wrong ? Look.night.color : .white).padding(.top, clamp(z.h * 0.012, 7, 14))
            Text(tile.how).font(Face.font(howSize)).foregroundColor(wrong ? Look.night.color : look.soft.color).padding(.top, 2)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .padding(.vertical, clamp(z.h * 0.022, 13, 24)).padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(wrong ? .white : look.mat.color))
        .scaleEffect(shown.on ? 1 : 0.9).offset(y: shown.on ? 0 : 26).opacity(shown.on ? 1 : 0)
        .onAppear { if Pictures.on { shown.on = true } else { withAnimation(.spring(response: 0.42, dampingFraction: 0.66).delay(Double(order) * 0.11 + 0.25)) { shown.on = true } } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tile.part): \(tile.big == "✓" || tile.big == "✕" ? "" : tile.big + " " + tile.unit) \(tile.how)")
    }
}

/// A switch a view keeps for itself. (SwiftUI's own State wrapper needs all of Xcode since the macOS 27 tools, and
/// this app should build with just the Command Line Tools.)
final class Flag: ObservableObject { @Published var on = false }

/// Set while the app draws itself into a picture, where nothing can fade in.
enum Pictures { static var on = false }

/// Which mouse is about to be tested.
struct MiceNote: View {
    @ObservedObject var mice: MouseList
    let look: Look, size: CGFloat, wide: CGFloat

    private var line: String {
        let names = mice.mice.map { $0.isReceiver ? "a mouse on a USB receiver" : $0.name }
        switch names.count {
        case 0: return "I can’t find a mouse yet. Plug one in, or switch it on."
        case 1: return "I found \(names[0]). Nothing leaves this Mac."
        default: return "I found \(names.dropLast().joined(separator: ", ")) and \(names.last!). Move the one you want to test."
        }
    }

    var body: some View {
        Text(Face.lines(line, size: size, within: min(wide, size * 27)).joined(separator: "\n")).font(Face.font(size)).foregroundColor(look.soft.color).lineSpacing(size * 0.14)
            .fixedSize().allowsHitTesting(false)
    }
}

// MARK: - buttons

struct BigButton: View {
    let title: String, size: CGFloat, look: Look
    var second = false
    let action: () -> Void
    @StateObject private var over = Flag()

    var body: some View {
        let dark = second && look.isMono
        let fill = !second ? (over.on ? look.goHover : look.go) : dark ? (over.on ? RGB(0x45454e) : look.track) : (over.on ? RGB(0xe4eeee) : .white)
        Button(action: action) {
            Text(title).font(Face.font(size, .heavy)).foregroundColor(dark ? .white : second ? Look.night.color : look.ink.color).fixedSize()
                .padding(.horizontal, size * 1.15).padding(.vertical, size * 0.6)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(fill.color))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(Sink())
        .onHover { over.on = $0 }
    }
}

private struct Sink: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.offset(y: configuration.isPressed ? 3 : 0).animation(.easeOut(duration: 0.1), value: configuration.isPressed) }
}

struct LinkButton: View {
    let title: String, size: CGFloat, look: Look
    var bright = false
    let action: () -> Void
    @StateObject private var over = Flag()

    var body: some View {
        Button(action: action) {
            Text(title).font(Face.font(size, .bold)).foregroundColor(bright ? look.go.color : .white).fixedSize()
                .padding(.bottom, 7)
                .overlay(alignment: .bottom) { Rectangle().fill(bright ? look.go.color : over.on ? Color.white : look.line.color).frame(height: 3) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over.on = $0 }
    }
}

/// Puts things next to each other and starts a new line when they don't fit.
struct Rows: Layout {
    var spacing: CGFloat, lineSpacing: CGFloat

    private func place(_ width: CGFloat, _ views: Subviews) -> (CGSize, [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, row: [(Int, CGSize)] = [], spots = [CGPoint](repeating: .zero, count: views.count), widest: CGFloat = 0
        func close() {
            let h = row.map { $0.1.height }.max() ?? 0
            for (i, s) in row { spots[i].y = y + (h - s.height) / 2 }
            y += h + lineSpacing
            row = []
            x = 0
        }
        for (i, v) in views.enumerated() {
            let s = v.sizeThatFits(.unspecified)
            if s.width == 0 { continue }
            if x > 0 && x + s.width > width { close() }
            spots[i].x = x
            row.append((i, s))
            x += s.width + spacing
            widest = max(widest, x - spacing)
        }
        close()
        return (CGSize(width: widest, height: max(0, y - lineSpacing)), spots)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? 10_000, subviews).0 }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(b.width, subviews).1) { v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified) }
    }
}

// MARK: - drawings

/// The headline. It sits in a canvas with some room round it, because the letters lean out of line.
struct HeadlineView: View {
    let stage: Stage
    @ObservedObject var pulse: Pulse
    let size: CGFloat, width: CGFloat
    let lines: [String]
    private let room: CGFloat = 70

    var body: some View {
        let height = CGFloat(max(1, lines.count)) * size * Stage.leading
        Color.clear.frame(width: width, height: height)
            .background(GeometryReader { g -> Color in
                let f = g.frame(in: .named("window"))
                DispatchQueue.main.async { if stage.headAt != f.origin { stage.headAt = f.origin }; if stage.headSize != size { stage.headSize = size } }
                return Color.clear
            })
            .overlay(Canvas { g, _ in _ = pulse.beat; stage.drawHeadline(g, inset: room) }.frame(width: width + room * 2, height: height + room * 2))
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(lines.joined(separator: " "))
            .accessibilityAddTraits(.isHeader)
    }
}

struct DiscView: View {
    @ObservedObject var flow: Flow
    let stage: Stage
    @ObservedObject var pulse: Pulse
    let S: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        Circle().fill(flow.look.disc.color).frame(width: S, height: S)
            .background(GeometryReader { g -> Color in
                let f = g.frame(in: .named("window"))
                DispatchQueue.main.async { stage.disc = CGPoint(x: f.midX, y: f.midY) }
                return Color.clear
            })
            .overlay(Canvas { g, _ in _ = pulse.beat; stage.drawDisc(g, scale: scale) }.frame(width: S * (1 + Stage.overflow * 2), height: S * (1 + Stage.overflow * 2)))
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stage.talking ? "The mouse on the screen says: \(stage.line)" : "A picture of a mouse that copies what yours does")
    }
}

struct TrailView: View {
    let stage: Stage
    @ObservedObject var pulse: Pulse
    var body: some View { Canvas { g, _ in _ = pulse.beat; stage.drawTrail(g) } }
}

struct WaterView: View {
    let stage: Stage
    @ObservedObject var pulse: Pulse
    var body: some View { Canvas { g, _ in _ = pulse.beat; stage.drawWater(g) } }
}
