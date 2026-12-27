// Helper.swift
// The small panel that stays under the System Settings window while the permission is given. The icon in it is the
// real app: people drag it up into the Input Monitoring list. The panel follows the window, hides when it's closed,
// and says what to do next.

import SwiftUI
import AppKit

final class Helper: ObservableObject {
    enum Moment { case drag, dragging, dropped, turnOn, done }
    @Published private(set) var stage = Moment.drag
    @Published private(set) var slow = false        // it has taken a while, so another way is offered
    @Published private(set) var look = Look.teal

    private weak var flow: Flow?
    private var panel: NSPanel?
    private var timer: Timer?
    private var shownAt = Date()
    static let size = CGSize(width: 580, height: 172)

    init(flow: Flow) { self.flow = flow }

    /// macOS has the app in its list, but the switch is off.
    var inList = false {
        didSet { if inList && stage != .done { stage = .turnOn } else if !inList && stage == .turnOn { stage = .drag } }
    }

    func refresh() { look = flow?.look ?? .teal }

    func show() {
        refresh()
        stage = .drag
        slow = false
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

    func drag(started: Bool, accepted: Bool = false) {
        guard stage != .done else { return }
        withAnimation(.easeOut(duration: 0.15)) { stage = started ? .dragging : accepted ? .dropped : .drag }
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
        guard stage == .dragging || front == Helper.settings || front == Access.bundleID, let w = settingsWindow() else {
            if panel.isVisible && stage != .done { panel.orderOut(nil) }
            return
        }
        if !slow && Date().timeIntervalSince(shownAt) > 25 && (stage == .drag || stage == .dropped) { withAnimation { slow = true } }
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
    private var look: Look { helper.look }

    private var title: String {
        switch helper.stage {
        case .drag: return "Drag me up into the list."
        case .dragging: return "Now drop me in the list."
        case .dropped: return "Good. Now check my switch."
        case .turnOn: return "I’m in. Turn my switch on."
        case .done: return "That’s it. Thank you."
        }
    }

    private var more: String {
        switch helper.stage {
        case .done: return "Let’s go back to your mouse."
        case .turnOn: return "macOS may ask for your password first."
        default: return helper.slow ? "Not working? Click the + under the list and pick Mouse Rate in Applications." : "macOS may ask for your password. Then make sure my switch is on."
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white)
                VStack(spacing: 5) {
                    DragIcon(helper: helper).frame(width: 74, height: 74).opacity(helper.stage == .dragging ? 0.3 : 1)
                    Text("Mouse Rate").font(Face.font(16, .bold)).foregroundColor(Look.night.color)
                }
            }
            .frame(width: 124, height: 124)
            .offset(y: hop.on ? -9 : 5)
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
        .onAppear { if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { withAnimation(.easeInOut(duration: 0.62).repeatForever(autoreverses: true)) { hop.on = true } } }
    }
}

/// The app's icon. Dragging it drags the app itself.
struct DragIcon: NSViewRepresentable {
    let helper: Helper
    func makeNSView(context: Context) -> DragIconView { DragIconView(helper: helper) }
    func updateNSView(_ v: DragIconView, context: Context) {}
}

final class DragIconView: NSImageView, NSDraggingSource {
    private let helper: Helper
    private var from: NSPoint?

    init(helper: Helper) {
        self.helper = helper
        super.init(frame: .zero)
        image = Brand.iconFile ?? NSApp.applicationIconImage
        imageScaling = .scaleProportionallyUpOrDown
        isEditable = false
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        setAccessibilityLabel("Mouse Rate. Drag it into the list.")
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with e: NSEvent) { from = e.locationInWindow }

    override func mouseDragged(with e: NSEvent) {
        guard let start = from, hypot(e.locationInWindow.x - start.x, e.locationInWindow.y - start.y) > 3 else { return }
        from = nil
        let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
        item.setDraggingFrame(bounds, contents: image)
        beginDraggingSession(with: [item], event: e, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { [.copy, .link, .generic] }
    func draggingSession(_ session: NSDraggingSession, willBeginAt p: NSPoint) { helper.drag(started: true) }
    func draggingSession(_ session: NSDraggingSession, endedAt p: NSPoint, operation: NSDragOperation) { helper.drag(started: false, accepted: operation != []) }
}

#if TESTING
extension Helper {
    func pretend(_ m: Moment) { stage = m }
    var shownPanel: NSPanel? { panel }
    var target: CGRect? { settingsWindow() }
}
#endif
