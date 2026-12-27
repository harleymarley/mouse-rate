// Capture.swift
// Hears the mouse anywhere in the window: movement, every button (also back and forward) and the wheel.
// It only hears what happens over Mouse Rate's own window, like any other app.

import SwiftUI
import AppKit

final class CaptureView: NSView {
    weak var flow: Flow?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func menu(for event: NSEvent) -> NSMenu? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        flow?.stage.view = self
        flow?.stage.wake()
    }

    private func moved(_ e: NSEvent) { flow?.pointer(convert(e.locationInWindow, from: nil), at: e.timestamp * 1000) }
    override func mouseMoved(with e: NSEvent) { moved(e) }
    override func mouseEntered(with e: NSEvent) { moved(e) }
    override func mouseExited(with e: NSEvent) { flow?.stage.pointerLeft() }
    override func mouseDragged(with e: NSEvent) { moved(e) }
    override func rightMouseDragged(with e: NSEvent) { moved(e) }
    override func otherMouseDragged(with e: NSEvent) { moved(e) }

    /// AppKit's numbers, as the test counts them: 0 left, 1 middle, 2 right, 3 back, 4 forward.
    private func number(_ e: NSEvent) -> Int { e.buttonNumber == 2 ? 1 : e.buttonNumber }
    override func mouseDown(with e: NSEvent) { flow?.down(0, at: e.timestamp * 1000) }
    override func mouseUp(with e: NSEvent) { flow?.up(0, at: e.timestamp * 1000) }
    override func rightMouseDown(with e: NSEvent) { flow?.down(2, at: e.timestamp * 1000) }
    override func rightMouseUp(with e: NSEvent) { flow?.up(2, at: e.timestamp * 1000) }
    override func otherMouseDown(with e: NSEvent) { flow?.down(number(e), at: e.timestamp * 1000) }
    override func otherMouseUp(with e: NSEvent) { flow?.up(number(e), at: e.timestamp * 1000) }

    override func scrollWheel(with e: NSEvent) {
        guard e.momentumPhase.isEmpty else { return }     // coasting after a swipe on a Magic Mouse isn't the wheel
        let away = e.isDirectionInvertedFromDevice ? -e.scrollingDeltaY : e.scrollingDeltaY
        flow?.roll(away, steps: !e.hasPreciseScrollingDeltas, at: e.timestamp * 1000)
    }
}

struct Capture: NSViewRepresentable {
    let flow: Flow
    func makeNSView(context: Context) -> CaptureView { let v = CaptureView(); v.flow = flow; flow.stage.view = v; return v }
    func updateNSView(_ v: CaptureView, context: Context) { v.flow = flow }
}
