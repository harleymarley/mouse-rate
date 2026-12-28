// Flow.swift
// The test itself, one screen at a time: what each screen says, what it waits for, and what comes next.
// The four steps and their words are the same as on the website.

import SwiftUI
import AppKit

final class Flow: ObservableObject {
    enum Step: Int, CaseIterable { case move, click, scroll, speed
        var name: String { ["Move", "Click", "Scroll", "Speed"][rawValue] }
    }

    struct Action: Identifiable {
        enum Kind { case main, second, link, tip }
        let id: String
        var title: String
        let kind: Kind
        let run: () -> Void
        init(_ title: String, _ kind: Kind = .main, id: String? = nil, _ run: @escaping () -> Void) { self.id = id ?? title; self.title = title; self.kind = kind; self.run = run }
    }

    struct Tile: Identifiable {
        let id: Int
        let big: String      // a number, a tick or a cross
        let unit: String
        let part: String
        let how: String
        let wrong: Bool
    }

    // MARK: what the window shows

    @Published private(set) var screen = Screen.start
    @Published private(set) var step: Step?
    @Published private(set) var text = ""
    @Published private(set) var fine = ""
    @Published private(set) var actions: [Action] = []
    @Published private(set) var results: [Step: String] = [:]
    @Published private(set) var filled: CGFloat = 0       // of the step that is on
    @Published private(set) var live = 0                  // the Hz while the mouse moves
    @Published private(set) var meter: Int?               // the lit box on the scale
    @Published private(set) var meterTag = ""
    @Published private(set) var tiles: [Tile] = []
    @Published private(set) var canSkip = false
    @Published private(set) var look = Look.teal
    @Published var cheeky = true { didSet { if made && cheeky != oldValue { cheekyChanged() } } }
    /// Reading the saved setting in init counts as a change too, and nothing may start that early.
    private var made = false

    let stage = Stage()
    let game = GameMouse()
    let monitor: HIDMonitor
    let mice: MouseList
    var helper: Helper?

    // MARK: what the mouse did

    private(set) var rate = 0
    private(set) var device: MouseDevice?
    private var clicks = ButtonProbe(), wheel = WheelProbe()
    private var lanes: [String: SpeedProbe] = [:], laneDevice: [String: MouseDevice] = [:]
    private var trackpadAt = -1e12
    private var race = (count: 0, from: 0.0, score: 0.0, close: false)
    private var rolled = (ms: 0.0, last: 0.0), leftover: CGFloat = 0
    private var idleAt = 0.0, lastSaid = 0.0, deafUntil = 0.0
    private var words = "", movedOn = false
    /// How long the pointer has moved in this window, and when it last did.
    private var pointed = (ms: 0.0, last: 0.0)

    /// macOS 14 and newer pass on every report without a permission (GameMouse.swift). On macOS 13, or if nothing arrives
    /// that way, the app counts with HIDMonitor.swift, and that needs Input Monitoring.
    private(set) var needsList = !GameMouse.works

    init(monitor: HIDMonitor = HIDMonitor(), mice: MouseList = MouseList()) {
        self.monitor = monitor
        self.mice = mice
        let d = UserDefaults.standard
        look = Look.all.first { $0.id == d.string(forKey: "look") } ?? .teal
        cheeky = d.object(forKey: "cheeky") as? Bool ?? true
        stage.look = look
        stage.cheeky = cheeky
        stage.onFrame = { [weak self] t, dt in self?.frame(t, dt) ?? false }
        made = true
    }

    private var clock: Double { CACurrentMediaTime() * 1000 }

    // MARK: colors and cheeky mode

    private var painting = 0

    /// Colors the mouse in the background. It fades in when it's ready.
    func paint() {
        painting += 1
        let turn = painting, look = self.look
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // the plain pictures are read again for every color set, so they don't take up memory in between
            let art = autoreleasepool { Art.Files(Bundle.main.url(forResource: "mouse", withExtension: nil)).map { Art(look: look, files: $0) } }
            DispatchQueue.main.async { if let self = self, let art = art, self.painting == turn { self.stage.art = art; self.stage.wake() } }
        }
    }

    func choose(_ new: Look) {
        guard new != look else { return }
        look = new
        stage.look = new
        UserDefaults.standard.set(new.id, forKey: "look")
        show(words)
        stage.headPulse.now()
        stage.trailPulse.now()
        paint()
        helper?.refresh()
        stage.wake()
    }

    private func cheekyChanged() {
        stage.cheeky = cheeky
        UserDefaults.standard.set(cheeky, forKey: "cheeky")
        switch screen {
        case .start, .install, .allow: go(screen)
        case .speed where race.from == 0: go(.speed)
        case .end: finish()
        case .moved, .clicked, .wheeled: if cheeky { talk(topic) } else { quiet() }
        default: if !cheeky { stage.hush(); stage.wake() }
        }
    }

    // MARK: small helpers

    private func plain(_ a: String, _ b: String) -> String { cheeky ? b : a }

    private func tinted(_ t: String) -> String {
        t.replacingOccurrences(of: "{go}", with: look.bright).replacingOccurrences(of: "{wheel}", with: look.wheelBright)
    }

    private func show(_ t: String) { words = t; let new = tinted(t); if text != new { text = new } }
    private func tell(_ t: String, for ms: Double = 0, big: Bool = false, color: RGB? = nil) { stage.say(tinted(t), for: ms, big: big, color: color) }

    /// A line now and then, but never on top of the last one.
    private func chirp(_ topic: Lines, every gap: Double) {
        guard cheeky, clock - lastSaid >= gap else { return }
        lastSaid = clock
        tell(topic.deal(), for: 3200)
    }

    private var later: [String: DispatchWorkItem] = [:]
    private func after(_ ms: Double, _ name: String, _ f: @escaping () -> Void) {
        later[name]?.cancel()
        let w = DispatchWorkItem(block: f)
        later[name] = w
        DispatchQueue.main.asyncAfter(deadline: .now() + ms / 1000, execute: w)
    }

    /// On a screen that waits for the person, the mouse says something new every five seconds.
    private var topic = Lines.start
    private func talk(_ t: Lines) {
        topic = t
        guard cheeky else { return }
        let lines = t.all
        var i = 0
        func next() {
            tell(lines[i % lines.count])
            if i > 0 { stage.nod() }
            i += 1
            after(5000, "talk") { next() }
        }
        next()
    }
    private func quiet() { later["talk"]?.cancel(); stage.hush(); stage.wake() }

    private func open(_ address: String) { if let u = URL(string: address) { NSWorkspace.shared.open(u) } }

    // MARK: going to a screen

    func go(_ s: Screen) {
        later.values.forEach { $0.cancel() }
        later = [:]
        let t = clock
        if stage.now == 0 { stage.now = t }
        screen = s
        stage.screen = s
        stage.screenAt = t
        idleAt = t
        movedOn = false
        stage.leftLabel = ""; stage.rightLabel = ""
        stage.light()
        stage.arrowOn = false
        stage.trailOn = false
        stage.hush()
        for k in Art.Key.allCases { stage.set(k) { $0.to = 0; $0.want = 0 } }
        clicks.racing = false
        monitor.counting = false; game.counting = false
        fine = ""; actions = []; tiles = []; canSkip = false; meter = nil; meterTag = ""; live = 0; filled = 0
        if s != .allow { helper?.close() }
        stayAwake(s != .start && s != .install && s != .end)
        enter(s)
        stage.wake()
        let said = stage.headline.joined(separator: " ") + " " + text
        NSAccessibility.post(element: NSApp.mainWindow as Any, notification: .announcementRequested,
                             userInfo: [.announcement: said, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    /// macOS slows down apps it thinks nobody is looking at. That mustn't happen halfway through a test, or while
    /// System Settings covers the window.
    private var activity: NSObjectProtocol?
    private func stayAwake(_ on: Bool) {
        if on && activity == nil { activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Testing a mouse") }
        else if !on, let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
    }

    private func enter(_ s: Screen) {
        switch s {
        case .start: enterStart()
        case .install: enterInstall()
        case .allow: enterAllow()
        case .move: enterMove()
        case .moved: enterMoved()
        case .left: enterLeft()
        case .right: enterRight()
        case .clicked: enterClicked()
        case .wheel: enterWheel()
        case .wheeled: enterWheeled()
        case .speed: enterSpeed()
        case .end: enterEnd()
        }
    }

    // MARK: before the test

    private func enterStart() {
        step = nil; results = [:]; rate = 0; device = nil; race = (0, 0, 0, false)
        clicks = ButtonProbe(); wheel = WheelProbe()
        for k in Art.Key.allCases { stage.set(k) { $0.bad = false } }
        stage.wheelBad = false
        stage.want = Stage.rest
        stage.showRing(.whole, 0)
        stage.write(["Is your mouse", "any good?"])
        show("This free test checks its speed, buttons and wheel in about a minute. The mouse on the screen shows you what to do.")
        actions = [Action("Start the test") { [weak self] in self?.begin() }]
        if cheeky { talk(.start) } else { tell("Move yours. I copy it.") }
    }

    /// The first step, or whatever has to happen before it.
    func begin() {
        if !needsList { go(.move); return }
        if !Home.installed && !skippedMove { go(.install); return }
        go(canListen() ? .move : .allow)
    }

    private var skippedMove = false

    private func canListen() -> Bool { monitor.running || (Access.answer() == .granted && monitor.start()) }

    private func enterInstall() {
        step = nil
        stage.want = Stage.rest
        stage.showRing(.whole, 0)
        stage.write(["Put me in", "Applications first."])
        show(Home.older == nil ? "macOS only remembers a permission for apps that live there. I can move myself."
             : "macOS only remembers a permission for apps that live there. I can move myself, and I’ll replace the old copy.")
        actions = [Action("Move me there", id: "move") { [weak self] in self?.moveIn() },
                   Action("Not now", .link) { [weak self] in self?.skippedMove = true; self?.begin() }]
    }

    private func moveIn() {
        rename("move", "Moving")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try Home.moveIn() }
            DispatchQueue.main.async {
                switch result {
                case .success(let place):
                    Access.resume(at: .allow)
                    Access.reopen(place) { self?.moveFailed("It’s in Applications now. Open it from there.") }
                case .failure: self?.moveFailed("That didn’t work. Quit Mouse Rate, drag it into Applications yourself, and open it from there.")
                }
            }
        }
    }

    private func moveFailed(_ t: String) {
        guard screen == .install else { return }
        rename("move", "Try again")
        show(t)
    }

    private func rename(_ id: String, _ title: String) { if let i = actions.firstIndex(where: { $0.id == id }) { actions[i].title = title } }

    // MARK: the permission

    /// How many times the person has been to the list. After the first, the page explains more.
    private(set) var visits = 0
    private var asking = false

    private func enterAllow() {
        step = nil
        stage.want = Stage.rest
        stage.showRing(.whole, 0)
        stage.write(["macOS needs", "your okay."])
        show("An app can only read your mouse if you say so. Press the button, and turn on my switch in the list that opens.")
        fine = "The list talks about your keyboard, because this permission covers both. I only count how often your mouse reports. I don’t look at what’s in the reports, and I can’t send anything, because I have no network code."
        actions = [Action("Open the list", id: "open") { [weak self] in self?.openList() },
                   Action("Skip the speed", .link) { [weak self] in self?.skip() }]
    }

    private func openList() {
        rename("open", "Opening the list")
        visits += 1
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let already = Access.freshAnswer() == .granted
            if !already { Access.forget() }      // an old entry would look switched on and not count
            DispatchQueue.main.async {
                guard let self = self, self.screen == .allow else { return }
                self.rename("open", "Open it again")
                if already { self.allowed(); return }
                Access.resume(at: .move)         // System Settings may offer to quit and reopen the app
                self.show("Turn on my switch in the list. If macOS asks something first, click Open System Settings. I’ll notice, and we’ll go on from there.")
                DispatchQueue.global(qos: .userInitiated).async { Access.ask() }
                self.after(900, "list") { [weak self] in     // if macOS has a question, it comes up first
                    guard let self = self, self.screen == .allow else { return }
                    Access.openList()
                    self.helper?.show()
                }
                self.watch()
            }
        }
    }

    /// Asks macOS once a second until the switch is on. If someone walks away from it, less often.
    private func watch() {
        after(clock - stage.screenAt < 600_000 ? 1000 : 6000, "watch") { [weak self] in
            guard let self = self, self.screen == .allow else { return }
            if self.asking { self.watch(); return }
            self.asking = true
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let a = Access.freshAnswer()
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.asking = false
                    guard self.screen == .allow else { return }
                    if a == .granted { self.allowed() } else { self.helper?.inList = a == .denied; self.watch() }
                }
            }
        }
    }

    /// The switch is on. This process may still have the old answer, and then a fresh copy of the app takes over.
    private func allowed() {
        helper?.thank()
        if monitor.start() { after(700, "go") { [weak self] in NSApp.activate(ignoringOtherApps: true); self?.go(.move) }; return }
        show("That’s it, thank you. I’m reopening so it counts.")
        Access.resume(at: .move)
        after(1500, "go") { Access.reopen() }
    }

    /// Called when the app opens. Goes on where it left off if it was only moved or reopened for the permission.
    func arrive() {
        paint()
        game.start()
        let back = Access.takeResume()
        guard back == .allow || back == .move else { go(.start); return }
        needsList = true
        if canListen() { go(.move); if cheeky { tell(Lines.allowed.deal(), for: 2600) }; return }
        go(.allow)
        if back == .move { didNotStick() }
    }

    /// The person has been to the list, but this copy still isn't allowed to listen.
    private func didNotStick() {
        let others = Home.strays()
        if let old = others.first {
            show("macOS gave the okay to another copy of me, in “\(old.deletingLastPathComponent().lastPathComponent)”. Move that one to the Trash, and then we’ll do this again.")
            actions.insert(Action("Move it to the Trash", .link, id: "trash") { [weak self] in
                NSWorkspace.shared.recycle(others) { _, error in DispatchQueue.main.async { error == nil ? self?.go(.allow) : NSWorkspace.shared.activateFileViewerSelecting(others) } }
            }, at: 1)
        } else {
            show("macOS didn’t keep that. Let’s do it once more. I’ll clear the old entry first.")
        }
        fine = "For support: version \(AppConfig.version), macOS says \(Access.answer()), code \(String(format: "%08x", UInt32(bitPattern: monitor.lastOpenCode))), in \(Home.here.deletingLastPathComponent().path)."
    }

    /// System Settings can quit the app to make the permission count. Then it should carry on by itself.
    func leaving() { if screen == .allow && visits > 0 { Access.resume(at: .move) } }

    // MARK: 1, speed

    private func enterMove() {
        if needsList { guard monitor.running || monitor.start() else { go(.allow); return } } else { game.start() }
        step = .move
        lanes = [:]; laneDevice = [:]; rate = 0; device = nil; pointed = (0, 0)
        if needsList { monitor.counting = true } else { game.counting = true }
        stage.want = Stage.moving
        stage.showRing(.whole, 0)
        stage.lastMove = -1e12
        stage.trailOn = true
        canSkip = true
        stage.write(["Move your mouse", "in circles."], mark: "in circles")
        show(plain("Keep going until the ring is full.", "Nice, steady circles. Don’t stop until the ring is full."))
    }

    private func listen(_ t: Double) {
        var fresh = 0
        for r in needsList ? monitor.take() : game.take() {
            if r.device.isTrackpad { trackpadAt = t; continue }
            lanes[r.key, default: SpeedProbe()].feed(r.times)
            laneDevice[r.key] = r.device
            if r.key == busiest { fresh = r.times.count }
        }
        guard !movedOn else { return }
        guard let key = busiest, let lane = lanes[key] else {
            // There's a mouse and the pointer moves, but macOS doesn't pass anything on. Then it takes the permission after all.
            if !needsList && !mice.mice.isEmpty && pointed.ms > 1500 && t - trackpadAt > 3000 { needsList = true; begin(); return }
            if t - stage.screenAt > 2500 {
                show(mice.mice.isEmpty ? "I can’t find a mouse yet. Plug one in, or switch it on."
                     : t - trackpadAt < 1500 ? "That’s the trackpad. Move the mouse you want to test." : words)
            }
            return
        }
        stage.lastMove = max(stage.lastMove, lane.lastReport)
        stage.addDots(fresh, to: stage.pointer, at: t)
        set(ring: CGFloat(lane.progress))
        if lane.steady > 250, lane.shown > 0, t - liveAt > 160 { liveAt = t; if live != lane.shown { live = lane.shown } }
        if lane.steady > 250 && t - lane.lastReport > 900 { show(plain("Don’t stop yet. Keep going until the ring is full.", "Don’t stop now. Keep going until the ring is full.")) }
        if lane.done {
            movedOn = true
            rate = lane.result
            device = laneDevice[key]
            monitor.counting = false; game.counting = false
            after(380, "go") { [weak self] in self?.go(.moved) }
        }
    }

    private var liveAt = 0.0
    private var busiest: String? { lanes.max { $0.value.total < $1.value.total }?.key }

    /// Fills the ring and the bar at the bottom.
    private func set(ring v: CGFloat) {
        stage.ringTo = v
        let f = screen == .left ? v / 2 : screen == .right ? 0.5 + v / 2 : v
        if abs(f - filled) > 0.004 || f == 0 || f == 1 { filled = f }
        stage.wake()
    }

    private func enterMoved() {
        step = .move
        let n = grouped(rate), tier = Tier(rate: rate)
        results[.move] = "\(n) Hz"
        stage.want = Stage.rest
        stage.showRing(.whole, 1)
        stage.ringFlash = 0.9
        stage.write(["\(n) Hz.", ["That’s slow.", "That’s basic.", "That’s good.", "That’s great.", "That’s overkill."][tier.rawValue]])
        show("Your mouse tells the computer where it is \(tier.rawValue < 2 ? "only " : "")\(n) times a second. "
             + ["The pointer can fall behind your hand.", "That’s fine for everyday work. A faster one feels smoother.", "A 1,000 would be a little smoother still.",
                "The pointer stays right with your hand.", "Most people never feel a difference past 1,000."][tier.rawValue])
        runMeter(to: tier)
        actions = [Action("Next: the buttons") { [weak self] in self?.go(.left) }]
        talk(tier.rawValue > 2 ? .fast : tier.rawValue > 0 ? .middle : .slow)
    }

    /// The light runs up the scale and stops on the person's own number.
    private func runMeter(to tier: Tier) {
        let end = tier.rawValue
        func hop(_ i: Int) {
            meter = i
            if i < end { after(170, "meter") { hop(i + 1) } } else { meterTag = rate == tier.markValue ? "Yours" : "Yours: \(grouped(rate))" }
        }
        hop(stage.still ? end : 0)
    }

    // MARK: 2, buttons

    private func enterLeft() {
        step = .click
        clicks = ButtonProbe()
        stage.want = Stage.clicking
        stage.showRing(.five, 0)
        canSkip = true
        stage.write(["Click the left", "button 5 times."], mark: "left")
        show("It’s the {go} one. Click anywhere in this window.")
        if cheeky { tell("Go on, give it a slap.") }
        stage.light(left: true)
        stage.leftLabel = "Left"
        point(-1, hop: 0, to: 0)
    }

    private func enterRight() {
        step = .click
        filled = 0.5
        stage.want = Stage.clicking
        stage.showRing(.five, 0)
        canSkip = true
        stage.write(["Now the right", "button, 5 times."], mark: "right")
        show("Same thing on the other side. It’s the {go} one again.")
        if cheeky { tell("Now the other cheek.") }
        stage.light(right: true)
        stage.rightLabel = "Right"
        point(1, hop: 0, to: 1)
    }

    /// Puts the arrow next to a button, or beside the wheel.
    private func point(_ side: Int, hop: CGFloat, to: CGFloat) {
        stage.arrowOn = true; stage.arrow = 0; stage.arrowSide = side; stage.arrowHop = hop; stage.arrowHopTo = to; stage.arrowUp = false
    }

    private var clickCount: Int { clicks.count(0) + clicks.count(2) }
    private func buttonName(_ b: Int?) -> String { b == 0 ? "left" : b == 2 ? "right" : "side" }

    private func enterClicked() {
        step = .click
        stage.want = Stage.rest
        stage.showRing(.whole, 1)
        stage.ringFlash = 0.9
        if clicks.faults > 0 {
            results[.click] = "worn out"
            stage.set(clicks.faultButton == 2 ? .right : .left) { $0.bad = true; $0.want = 1 }
            stage.write(["Your \(buttonName(clicks.faultButton)) button", "is wearing out."])
            show("One of your clicks was counted twice. The switch inside is getting old, so it will keep opening and closing things on you.")
            talk(.early)
        } else {
            results[.click] = "healthy"
            stage.write(["Both buttons", "are healthy."])
            show("All \(clickCount) clicks were counted once. A worn mouse counts some of them twice.")
            talk(.clean)
        }
        actions = [Action("Next: the wheel") { [weak self] in self?.go(.wheel) }]
    }

    // MARK: 3, wheel

    private static let rollFor = 8000.0

    private func enterWheel() {
        step = .scroll
        wheel = WheelProbe()
        rolled = (0, 0); leftover = 0
        stage.want = Stage.rolling
        stage.showRing(.whole, 0)
        for k in [Art.Key.left, .right] { stage.set(k) { $0.bad = false } }
        stage.wheelBad = false
        canSkip = true
        stage.write(["Roll the wheel", "up and down."], mark: "wheel")
        show("It’s the {wheel} part in the middle. Keep rolling until the ring is full.")
        if cheeky { tell(Lines.wheel.deal()) }
        stage.light(wheel: true)
        point(0, hop: 0, to: 0)
    }

    private func enterWheeled() {
        step = .scroll
        stage.want = Stage.rest
        stage.showRing(.whole, 1)
        stage.ringFlash = 0.9
        stage.wheelTurn = 0; stage.wheelSpeed = 0
        if wheel.bad {
            results[.scroll] = "skips"
            stage.wheelBad = true
            stage.wheelWant = 1
            stage.write(["Your wheel", "skips."])
            show("It jumped backwards \(wheel.slips) times while you rolled it. That’s usually dust or wear inside.")
            talk(.slips)
        } else {
            results[.scroll] = "smooth"
            stage.write(["Your wheel", "is fine."])
            show("It never jumped backwards, which is what a worn wheel does.")
            talk(.rolled)
        }
        actions = [Action("Last one: speed") { [weak self] in self?.go(.speed) }]
    }

    // MARK: 4, clicks a second

    private func enterSpeed() {
        step = .speed
        clicks.racing = true
        race = (0, 0, 0, false)
        stage.want = Stage.clicking
        stage.showRing(.whole, 1)
        for k in [Art.Key.left, .right] { stage.set(k) { $0.bad = false } }
        stage.wheelBad = false
        canSkip = true
        stage.write(["Click as fast", "as you can."], mark: "fast")
        show(plain("You have 5 seconds. The clock starts on your first click.", "You have 5 seconds, and the clock starts on your first click. Show us what that finger can do."))
        stage.light(left: true)
        stage.leftLabel = "Go"
        if cheeky { tell(Lines.third.deal()) }
        point(-1, hop: 0, to: 0)
    }

    // MARK: what the person does

    /// Buttons: 0 left, 1 middle, 2 right, 3 back, 4 forward.
    func down(_ b: Int, at t: Double) {
        let twice = clicks.down(b, at: t), key: Art.Key? = b == 0 ? .left : b == 2 ? .right : b == 3 ? .back : b == 4 ? .forward : nil
        if let k = key { stage.press(k, true) }
        if b == 1 { chirp(.middleButton, every: 0) }
        if let k = key, b > 2 {
            stage.set(k) { $0.want = 1 }
            if cheeky { chirp(b == 3 ? .back : .forward, every: 0); stage.squirt(b == 4 ? 116 : 110, b == 4 ? 324 : 404, -1, 0.3); stage.bump(0.35, 0, 0.5) }
            else { tell("Side button works.", for: 1600) }
        }
        switch screen {
        case .left, .right:
            let need = screen == .left ? 0 : 2
            idleAt = clock + 700
            stage.arrowHop = screen == .right ? 1 : 0
            guard b == need else { if b == 0 || b == 2 { tell(b == 2 ? "That’s the right one. Try the {go} one." : "That’s the left one. Try the {go} one.", for: 1900) }; break }
            let n = clicks.count(b), k: Art.Key = b == 0 ? .left : .right
            if twice { stage.set(k) { $0.bad = true }; tell("That click counted twice.", for: 2200) }
            if b == 0 { stage.leftLabel = String(min(5, n)) } else { stage.rightLabel = String(min(5, n)) }
            stage.labelAt = clock
            stage.slap(right: b == 2, twice: twice, power: 0.25 + CGFloat(n) * 0.13)
            set(ring: min(1, CGFloat(n) / 5))
            if !twice { chirp(b == 0 ? .first : .second, every: 260) }
            if n >= 5 && !movedOn { movedOn = true; after(1050, "go") { [weak self] in guard let self = self else { return }; self.go(self.screen == .left ? .right : .clicked) } }
        case .speed where b == 0:
            let now = clock
            idleAt = now
            if race.from == 0 && race.score == 0 { race.from = now; canSkip = false }
            guard race.from > 0 else { break }
            if !twice { race.count += 1 }
            stage.leftLabel = String(race.count)
            stage.labelAt = now
            stage.slap(right: false, twice: twice, power: min(1, 0.3 + CGFloat(race.count) * 0.025))
            if now - race.from > 4200 { if !race.close { race.close = true; chirp(.close, every: 0) } } else { chirp(.race, every: 850) }
        case .end:
            if twice { finish() } else if key != nil && b > 2 { after(2200, "turns") { [weak self] in self?.takeTurns() } }
        default: break
        }
        stage.wake()
    }

    func up(_ b: Int, at t: Double) {
        clicks.up(b, at: t)
        guard let k: Art.Key = b == 0 ? .left : b == 2 ? .right : b == 3 ? .back : b == 4 ? .forward : nil else { return }
        stage.press(k, false)
        if b > 2 { after(500, "side\(b)") { [weak self] in self?.stage.set(k) { $0.want = 0 } } }
    }

    /// `amount` is how far the wheel turned, away from the person above zero. A classic wheel sends one event a step.
    func roll(_ amount: CGFloat, steps classic: Bool, at t: Double) {
        guard amount != 0 else { return }
        var n = 0
        if classic { n = amount > 0 ? 1 : -1 }
        else { leftover += amount; while abs(leftover) >= 50 { let d: CGFloat = leftover > 0 ? 1 : -1; leftover -= d * 50; n += Int(d) } }
        let pixels = classic ? clamp(amount * 33, -120, 120) : amount
        stage.wheelSpeed = clamp(stage.wheelSpeed + pixels * 0.32, -60, 60)
        let now = clock
        idleAt = now + 900
        if screen == .end { stage.wake(); return }
        guard screen == .wheel else { stage.wake(); return }
        for _ in 0..<abs(n) { wheel.step(up: n > 0, at: t) }
        let gap = now - rolled.last
        if gap < 420 { rolled.ms += gap }
        rolled.last = now
        // the ring fills with time spent rolling, so it can't be over in one flick
        let f = min(rolled.ms / Flow.rollFor, Double(wheel.total) / 14)
        set(ring: CGFloat(min(1, f)))
        if n != 0 { stage.bump(0, n > 0 ? -0.14 : 0.14, 0); chirp(n > 0 ? .up : .down, every: 1500) }
        if f >= 1 && !movedOn { movedOn = true; after(700, "go") { [weak self] in self?.go(.wheeled) } }
        stage.wake()
    }

    func pointer(_ p: CGPoint, at t: Double) {
        if screen == .move {
            let gap = t - pointed.last
            if gap > 0 && gap < 100 { pointed.ms += gap }
            pointed.last = t
        }
        stage.pointerMoved(to: p, at: t)
    }

    func skip() {
        switch screen {
        case .allow: helper?.close(); Access.resume(at: nil); results[.move] = nil; go(.left)
        case .move: results[.move] = nil; go(.left)
        case .left, .right: results[.click] = clickCount > 0 ? nil : "skipped"; go(.wheel)
        case .wheel: results[.scroll] = "skipped"; go(.speed)
        case .speed: results[.speed] = "skipped"; go(.end)
        default: break
        }
    }

    // MARK: every frame

    /// What moves by itself while the test waits for the person.
    private func frame(_ t: Double, _ dt: Double) -> Bool {
        var busy = false
        if screen == .move { listen(t); busy = true }
        if screen == .allow || screen == .install {
            stage.lesson = stage.still ? 0.8 : CGFloat(((t - stage.screenAt) / 4200).truncatingRemainder(dividingBy: 1))
            busy = !stage.still
        }
        let waiting = stage.arrowOn && t - idleAt > (screen == .speed && race.from > 0 ? 9e9 : 900)
        stage.arrow += ((waiting ? 1 : 0) - stage.arrow) * 0.2
        if stage.arrow > 0.01 { busy = true }
        if stage.arrowOn && stage.arrowHop != stage.arrowHopTo {
            stage.arrowHop = stage.arrowHopTo > stage.arrowHop ? min(1, stage.arrowHop + 0.036 * CGFloat(dt * 60)) : 0
            if screen == .right { stage.arrow = 1 }
            busy = true
        }
        if waiting && !stage.still {   // show the move: press, press, press, or roll
            let beat = screen == .speed ? 260.0 : 1050.0, p = CGFloat(((t - idleAt).truncatingRemainder(dividingBy: beat)) / beat), press = p > 0.42 && p < 0.62
            stage.arrowBob = p < 0.42 ? pow(p / 0.42, 3) : p < 0.62 ? 1 : max(0, 1 - (p - 0.62) / 0.2)
            if screen == .left || screen == .speed { stage.buttons[.left]!.to = press ? 1 : 0 }
            if screen == .right && stage.arrowHop == 1 { stage.buttons[.right]!.to = press ? 1 : 0 }
            if screen == .wheel {
                let c = (t - idleAt).truncatingRemainder(dividingBy: 2600)
                stage.arrowUp = c > 1300
                stage.arrowBob = CGFloat(c.truncatingRemainder(dividingBy: 1300) / 1300)
                stage.wheelTurn += (stage.arrowUp ? 1 : -1) * 0.16 * CGFloat(dt * 60)
            }
            busy = true
        } else if waiting { stage.arrowBob = 1 }
        if cheeky && [.left, .right, .wheel].contains(screen) && !stage.talking && t - idleAt > 5000 && t - lastSaid > 6000 { lastSaid = t; tell(Lines.idle.deal(), for: 2600) }
        if screen == .speed && race.from > 0 {
            let left = CGFloat(max(0, 1 - (clock - race.from) / 5000))
            stage.ring = left; stage.ringTo = left
            filled = 1 - left
            busy = true
            if left <= 0 {
                race.score = Double(race.count) / 5
                race.from = 0
                results[.speed] = String(format: "%.1f a second", race.score)
                deafUntil = clock + 1100     // a stray fast click must not press anything
                go(.end)
            }
        }
        return busy
    }

    var ready: Bool { clock >= deafUntil }

    // MARK: the results

    private(set) var grade: Grade?
    private(set) var comment = ""
    private var turn = 0

    private func enterEnd() {
        step = nil
        stage.want = Stage.ending
        stage.showRing(.whole, 1)
        stage.ringFlash = 1
        finish()
    }

    /// Also runs again if a fault shows up after the answer.
    private func finish() {
        let worn = clicks.faults > 0, slips = wheel.bad, n = clickCount, b = clicks.faultButton
        let rolledIt = results[.scroll] != nil && results[.scroll] != "skipped"
        grade = Grade.of(rate: rate, wornButton: worn, badWheel: slips)
        let nothing = rate == 0 && n == 0 && !rolledIt
        var head: [String]
        if nothing { head = ["You skipped", "everything."] }
        else if worn { head = grade == .d || grade == .f ? ["No. A button is", "wearing out."] : ["Almost. A button", "is wearing out."] }
        else if slips { head = ["Almost. The", "wheel skips."] }
        else {
            switch grade {
            case .aPlus: head = ["Yes. As fast as", "mice get."]
            case .a: head = ["Yes. It’s a", "great mouse."]
            case .b: head = ["Yes. It’s a", "good mouse."]
            case .c: head = ["It’s okay. You", "can do better."]
            case .d: head = ["Not really. You", "can do better."]
            case .f: head = ["No. Time for a", "new mouse."]
            case nil: head = ["It works.", "Speed unknown."]
            }
        }
        stage.write(head)

        let got = grade.map { "It gets \($0.article) \($0.rawValue). " } ?? ""
        if nothing { show("Run it again and do at least the first one.") }
        else if worn { show(got + "Some clicks count twice, and that only gets worse.") }
        else if slips { show(got + "That’s usually dust. Try cleaning it first.") }
        else if let g = grade {
            let plainWords: [Grade: String] = [.aPlus: "No need to upgrade.", .a: "No need to upgrade.", .b: "A 1,000 Hz mouse would be smoother.", .c: "A 1,000 Hz mouse would feel smoother.",
                                               .d: "A 1,000 Hz mouse would feel a lot smoother.", .f: "Almost anything new will feel better."]
            let cheekyWords: [Grade: String] = [.aPlus: "Overkill. We love it.", .a: "Keep this one.", .b: "Pretty good. Not quite great.", .c: "Nothing wrong with it. Nothing exciting either.",
                                                .d: "We’d start shopping.", .f: "Oof."]
            show(got + (cheeky ? cheekyWords : plainWords)[g]!)
        } else { show("You skipped the first check, so there’s no grade.") }

        // the four boxes
        var list: [Tile] = [], said: [String] = []
        if rate > 0 { list.append(Tile(id: 0, big: grouped(rate), unit: "Hz", part: "Speed", how: Tier(rate: rate).name.lowercased(), wrong: false)); said.append("\(grouped(rate)) Hz") }
        if n > 0 {
            list.append(Tile(id: 1, big: worn ? "✕" : "✓", unit: "", part: worn ? buttonName(b).capitalized + " button" : "Buttons", how: worn ? "worn out" : "healthy", wrong: worn))
            said.append(worn ? "a worn-out \(buttonName(b)) button" : "healthy buttons")
        }
        if rolledIt {
            list.append(Tile(id: 2, big: slips ? "✕" : "✓", unit: "", part: "Wheel", how: slips ? "skips" : "smooth", wrong: slips))
            said.append(slips ? "a wheel that skips" : "a smooth wheel")
        }
        if race.score > 0 {
            let s = String(format: "%.1f", race.score)
            list.append(Tile(id: 3, big: s, unit: "", part: "Clicks", how: "a second", wrong: false))
            said.append("\(s) clicks a second")
        }
        tiles = list
        stage.wheelBad = slips
        stage.wheelWant = slips ? 1 : 0
        if worn, b == 0 || b == 2 { stage.set(b == 0 ? .left : .right) { $0.bad = true; $0.want = 1 } }

        let who = device.map { $0.isReceiver ? "My mouse" : "My \($0.name)" } ?? "My mouse"
        let last = said.popLast() ?? ""
        comment = who + " " + (grade.map { "got \($0.article) \($0.rawValue)" } ?? (worn || slips ? "needs help" : "passed")) + ": " + (said.isEmpty ? "" : said.joined(separator: ", ") + " and ") + last + "."

        if nothing { actions = [Action("Start again") { [weak self] in self?.go(.start) }]; return }
        actions = []
        if grade != nil { actions.append(Action("Share on the leaderboard") { [weak self] in self?.share() }) }
        actions.append(Action("Copy for YouTube", grade == nil ? .main : .second, id: "copy") { [weak self] in self?.copyForYouTube() })
        actions.append(Action("Test another mouse", .link) { [weak self] in self?.again() })
        actions.append(Action("Save as image", .link, id: "save") { [weak self] in self?.save() })
        actions.append(Action("Tip Jar", .tip) { [weak self] in self?.open(AppConfig.coffeeURL) })
        turn = 0
        takeTurns()
    }

    private var badResult: Bool { clicks.faults > 0 || wheel.bad }
    var mark: String { grade?.rawValue ?? (badResult ? "✕" : "✓") }
    var markColor: RGB? { badResult ? Look.fault : nil }

    /// The grade and the mouse take turns on its back.
    private func takeTurns() {
        guard screen == .end else { return }
        let lines = (badResult ? Lines.endBad : .end).all
        if turn % 2 == 0 || !cheeky { tell(mark, big: true, color: markColor) } else { tell(lines[(turn / 2) % lines.count]); stage.nod() }
        guard cheeky else { return }
        let wait = turn % 2 == 0 ? (turn == 0 ? 4200.0 : 5500) : 4200
        turn += 1
        after(wait, "turns") { [weak self] in self?.takeTurns() }
    }

    private func again() {
        monitor.stop()      // the next one may be a different mouse, so they're all looked for again
        go(.start)
    }

    private func copyForYouTube() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(comment, forType: .string)
        rename("copy", "Copied. Paste it there.")
        after(900, "video") { [weak self] in self?.open(AppConfig.videoURL) }
        after(4500, "copyBack") { [weak self] in self?.rename("copy", "Copy for YouTube") }
    }

    private func save() {
        let done = Report.save(self)
        if done { rename("save", "Saved"); after(2600, "saveBack") { [weak self] in self?.rename("save", "Save as image") } }
    }

    // MARK: sharing

    /// Mouse Rate has no network code, so sharing happens on the website. The results go after the # in the address,
    /// and the browser keeps that part to itself. Nothing is shared until the person presses Share there.
    var shareURL: URL? {
        guard rate > 0 else { return URL(string: AppConfig.siteURL + "/#board") }
        var d: [String: Any] = ["v": 1, "src": "app", "app": AppConfig.version, "hz": rate]
        if let m = device, !m.isReceiver { d["mouse"] = String(m.name.prefix(40)) }
        let n = clickCount, rolledIt = results[.scroll] != nil && results[.scroll] != "skipped"
        var parts: [Bool] = []
        if n > 0 { parts += [clicks.count(0) > 0, clicks.count(2) > 0] }
        if rolledIt { parts += [wheel.up > 0, wheel.down > 0] }
        if !parts.isEmpty { d["btn"] = ["got": parts.filter { $0 }.count, "of": parts.count, "core": !parts.contains(false) && !wheel.bad] as [String: Any] }
        if n > 0 { d["dc"] = ["phantom": min(50, clicks.faults), "clicks": min(200, max(n, clicks.faults))] }
        if race.score > 0 { d["cps"] = NSDecimalNumber(string: String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), min(30, race.score))) }
        guard let data = try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys]) else { return nil }
        let code = data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return URL(string: AppConfig.siteURL + "/#post=" + code)
    }

    private func share() { if let u = shareURL { NSWorkspace.shared.open(u) } }
    func seeLeaderboard() { open(AppConfig.siteURL + "/#board") }
}

#if TESTING
/// Made-up results, for the pictures in tests/Harness.swift.
extension Flow {
    func pretendNeedsList() { needsList = true }
    func pretend(rate r: Int, device d: MouseDevice) { rate = r; device = d; results[.move] = "\(grouped(r)) Hz" }
    func pretendMove(_ progress: Double, _ hz: Int) {
        go(.start)
        screen = .move; stage.screen = .move; stage.screenAt = stage.now; step = .move; canSkip = true; actions = []; stage.hush()
        stage.want = Stage.moving
        stage.write(["Move your mouse", "in circles."], mark: "in circles")
        text = "Nice, steady circles. Don’t stop until the ring is full."
        live = hz; filled = CGFloat(progress); stage.ring = CGFloat(progress); stage.ringTo = CGFloat(progress)
        stage.trailOn = true; movedOn = true
        for i in 0..<70 {
            let a = Double(i) * 0.09, p = CGPoint(x: 560 + cos(a) * 170, y: 420 + sin(a) * 130)
            stage.lastMove = Harness.clock
            stage.pointerMoved(to: p, at: Harness.clock)
            stage.addDots(12, to: p, at: Harness.clock)
            Harness.pass(self, 0.017)
        }
        stage.lastMove = Harness.clock
    }
    func pretendClicks(worn: Bool = false) {
        clicks = ButtonProbe()
        for b in [0, 2] { for i in 0..<5 { let t = Double(b * 10_000 + i * 300); _ = clicks.down(b, at: t); clicks.up(b, at: t + 60) } }
        if worn { _ = clicks.down(0, at: 50_000); clicks.up(0, at: 50_020); _ = clicks.down(0, at: 50_040); clicks.up(0, at: 50_090) }
        results[.click] = worn ? "worn out" : "healthy"
    }
    func pretendWheel(bad: Bool) {
        wheel = WheelProbe()
        for (i, c) in (bad ? "ddddudddduddd" : "dddddduuuuuu").enumerated() { wheel.step(up: c == "u", at: Double(i) * 40) }
        results[.scroll] = bad ? "skips" : "smooth"
    }
    func pretendRace(_ s: Double) { race.score = s; results[.speed] = String(format: "%.1f a second", s) }
    func endMeter() { later["meter"]?.cancel(); let t = Tier(rate: rate); meter = t.rawValue; meterTag = rate == t.markValue ? "Yours" : "Yours: \(grouped(rate))" }
}
#endif
