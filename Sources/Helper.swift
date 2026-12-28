// Helper.swift
// The small panel that stays under the System Settings window while the permission is given. It shows the row to look
// for and the switch to turn on, follows the window, hides when it's closed, and says what to do next.

import SwiftUI
import AppKit

final class Helper: ObservableObject {
    enum Moment { case turnOn, add, done }
    @Published private(set) var stage = Moment.turnOn
    @Published private(set) var look = Look.teal

    private weak var flow: Flow?
    private var panel: NSPanel?
    private var timer: Timer?
    private var shownAt = Date()
    static let size = CGSize(width: 580, height: 172)

    init(flow: Flow) { self.flow = flow }

    /// macOS has the app in its list, with the switch off. It gets there by asking. If it doesn't show up, the panel
    /// explains the + button.
    var inList = false { didSet { settle() } }

    private func settle() {
        guard stage != .done else { return }
        let next = inList || Date().timeIntervalSince(shownAt) < 6 ? Moment.turnOn : .add
        if next != stage { withAnimation(.easeOut(duration: 0.15)) { stage = next } }
    }

    func refresh() { look = flow?.look ?? .teal }

    func show() {
        refresh()
        stage = .turnOn
        shownAt = Date()
        if panel == nil {
            let p = NSPanel(contentRect: CGRect(origin: .zero, size: Helper.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .floating
            p.hidesOnDeactivate = false
            p.isMovableByWindowBackground = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentView = NSHostingView(rootView: HelperView(helper: self))
            panel = p
        }
        timer?.invalidate()
        let t = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in self?.follow() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func close() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
    }

    func thank() {
        withAnimation(.easeOut(duration: 0.2)) { stage = .done }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.close() }
    }

    private static let settings = "com.apple.systempreferences"

    /// The System Settings window, in AppKit's coordinates.
    private func settingsWindow() -> CGRect? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: Helper.settings).first, !app.isHidden,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let frames = list.compactMap { w -> CGRect? in
            guard w[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier, w[kCGWindowLayer as String] as? Int == 0,
                  let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.height > 240 else { return nil }
            return r
        }
        guard let r = frames.max(by: { $0.width * $0.height < $1.width * $1.height }), let first = NSScreen.screens.first else { return nil }
        return CGRect(x: r.minX, y: first.frame.maxY - r.maxY, width: r.width, height: r.height)
    }

    private func follow() {
        guard let panel = panel else { return }
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        guard front == Helper.settings || front == Access.bundleID, let w = settingsWindow() else {
            if panel.isVisible && stage != .done { panel.orderOut(nil) }
            return
        }
        let screen = NSScreen.screens.first { $0.frame.intersects(w) } ?? NSScreen.main, room = screen?.visibleFrame ?? w, s = Helper.size
        let x = clamp(w.midX - s.width / 2, room.minX + 12, room.maxX - s.width - 12)
        let y = max(w.minY - s.height - 12, room.minY + 12)     // under the window, or over its lower edge if there's no room
        let place = CGPoint(x: x.rounded(), y: y.rounded())
        if panel.frame.origin != place { panel.setFrameOrigin(place) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}

struct HelperView: View {
    @ObservedObject var helper: Helper
    @StateObject private var hop = Flag()
    @StateObject private var flip = Flag()
    private let beat = Timer.publish(every: 1.15, on: .main, in: .common).autoconnect()
    private var look: Look { helper.look }
    private var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private var title: String {
        switch helper.stage {
        case .turnOn: return "Turn my switch on."
        case .add: return "Add me with the +."
        case .done: return "That’s it. Thank you."
        }
    }

    private var more: String {
        switch helper.stage {
        case .turnOn: return "I’m in the list up there. macOS may ask for your password."
        case .add: return "Click the + under the list. Then pick Mouse Rate in Applications."
        case .done: return "Let’s go back to your mouse."
        }
    }

    var body: some View {
        HStack(spacing: 18) {
            card
            Canvas { g, size in
                if helper.stage == .done {
                    var c = g
                    c.translateBy(x: size.width / 2, y: size.height * 0.68)
                    Stage.tick(c, "✓", size.height * 0.68, look.go.color)
                } else { Stage.block(g, size.width / 2, 6, -.pi / 2, size.height / 126, look.go.color) }
            }
            .frame(width: 68, height: 74)
            .offset(y: hop.on ? -7 : 4)
            VStack(alignment: .leading, spacing: 9) {
                Text(title).font(Face.font(27, .heavy)).foregroundColor(.white).fixedSize(horizontal: false, vertical: true)
                Text(more).font(Face.font(18)).foregroundColor(look.soft.color).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .frame(width: Helper.size.width, height: Helper.size.height)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(look.desk.color))
        .overlay(alignment: .topTrailing) {
            Button(action: { helper.close() }) {
                Path { p in p.move(to: CGPoint(x: 8, y: 8)); p.addLine(to: CGPoint(x: 18, y: 18)); p.move(to: CGPoint(x: 18, y: 8)); p.addLine(to: CGPoint(x: 8, y: 18)) }
                    .stroke(look.line.color, style: StrokeStyle(lineWidth: 3, lineCap: .round)).frame(width: 26, height: 26).contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(8).accessibilityLabel("Close")
        }
        .onAppear { if !still { withAnimation(.easeInOut(duration: 0.62).repeatForever(autoreverses: true)) { hop.on = true } } }
        .onReceive(beat) { _ in if !still { withAnimation(.easeOut(duration: 0.18)) { flip.on.toggle() } } }
    }

    /// The row to look for: the app's icon, its name, and the switch turning on. Or the button that adds it.
    private var card: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white)
            VStack(spacing: 5) {
                Image(nsImage: Brand.iconFile ?? NSApp.applicationIconImage).resizable().frame(width: 54, height: 54)
                Text("Mouse Rate").font(Face.font(15, .bold)).foregroundColor(Look.night.color)
                if helper.stage == .add { PlusKey() } else { MiniSwitch(on: helper.stage == .done || still || flip.on) }
            }
        }
        .frame(width: 124, height: 132)
        .accessibilityHidden(true)
    }
}

/// A switch like the one in the list, in the color the person's Mac uses for it.
struct MiniSwitch: View {
    let on: Bool
    var body: some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(on ? Color(nsColor: .controlAccentColor) : Lesson.off.color)
            Circle().fill(Color.white).frame(width: 20, height: 20).padding(3)
        }
        .frame(width: 46, height: 26)
    }
}

/// The button under the list that adds an app.
struct PlusKey: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Lesson.off.color)
            Path { p in p.move(to: CGPoint(x: 23, y: 7)); p.addLine(to: CGPoint(x: 23, y: 19)); p.move(to: CGPoint(x: 17, y: 13)); p.addLine(to: CGPoint(x: 29, y: 13)) }
                .stroke(Look.night.color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        .frame(width: 46, height: 26)
    }
}

#if TESTING
extension Helper {
    func pretend(_ m: Moment) { stage = m }
    var shownPanel: NSPanel? { panel }
    var target: CGRect? { settingsWindow() }
}
#endif
