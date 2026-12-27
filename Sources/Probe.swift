// Probe.swift
// Works out what the mouse did. The rules are the same as the website's (probe.js), so a mouse gets the same
// grade in both places. If one of them changes, change the other one and the leaderboard's server too.
//
// Times are in milliseconds.

import Foundation

// MARK: - speed

/// The standard polling rate a reading is closest to, if it's close enough to call.
func standardRate(for rate: Double) -> Int? {
    guard rate > 60 else { return nil }
    let best = [125, 250, 500, 1000, 2000, 4000, 8000].min { abs(Double($0) - rate) < abs(Double($1) - rate) }!
    return abs(Double(best) - rate) / Double(best) <= 0.12 ? best : nil
}

/// Counts one mouse's reports while it moves.
struct SpeedProbe {
    /// How long a mouse has to keep moving. Pauses don't count.
    static let goal = 3400.0

    private(set) var steady = 0.0        // time spent moving
    private(set) var rate = 0.0          // reports a second, right now
    private(set) var lastReport = -1e12
    private var times: [Double] = []
    private var samples: [Double] = []
    private var lastSample = -1e12

    var progress: Double { min(1, steady / SpeedProbe.goal) }
    var done: Bool { steady >= SpeedProbe.goal && samples.count > 4 }
    /// Every report so far. The busiest connection stands for the mouse.
    private(set) var total = 0

    mutating func feed(_ fresh: [Double]) {
        guard let newest = fresh.last else { return }
        for t in fresh {
            let gap = t - lastReport
            if gap < 40 { steady += max(0, gap) }
            lastReport = t
            total += 1
            times.append(t)
        }
        if let first = times.firstIndex(where: { newest - $0 < 600 }), first > 0 { times.removeFirst(first) }
        rate = now()
        if newest - lastSample > 90 {
            lastSample = newest
            if rate > 0 { samples.append(rate) }
        }
    }

    /// Reports a second over the last stretch without a pause.
    private func now() -> Double {
        guard times.count > 8 else { return 0 }
        let end = times.count - 1
        var start = end
        while start > 0 && times[start] - times[start - 1] < 40 { start -= 1 }
        let n = end - start, span = times[end] - times[start]
        return n >= 8 && span >= 60 ? Double(n) / span * 1000 : 0
    }

    /// The middle of all the readings, as the standard rate it stands for.
    var result: Int {
        guard !samples.isEmpty else { return 0 }
        let middle = samples.sorted()[samples.count / 2]
        return standardRate(for: middle) ?? Int(middle.rounded())
    }

    /// The live number.
    var shown: Int { rate > 0 ? (standardRate(for: rate) ?? Int(rate.rounded())) : 0 }
}

// MARK: - buttons

/// Notices a switch that counts one press twice.
struct ButtonProbe {
    /// While someone clicks as fast as they can, only a gap no finger can make counts as a fault.
    var racing = false

    private var downs: [Int: Double] = [:]
    private var ups: [Int: Double] = [:]
    private var pressed: [Int: Int] = [:]
    private var extra: [Int: Int] = [:]
    private(set) var faults = 0
    private(set) var faultButton: Int?

    /// Returns true when this press was the mouse's own doing. A worn switch can bounce as you press,
    /// or as you let go. No finger presses again within 30 ms of letting go.
    mutating func down(_ button: Int, at t: Double) -> Bool {
        let gap = downs[button].map { t - $0 } ?? 1e9, sinceUp = ups[button].map { t - $0 } ?? 1e9
        let twice = racing ? gap < 35 : gap < 80 || sinceUp < 30
        downs[button] = t
        pressed[button, default: 0] += 1
        if twice { faults += 1; faultButton = button; extra[button, default: 0] += 1 }
        return twice
    }

    mutating func up(_ button: Int, at t: Double) { if downs[button] != nil { ups[button] = t } }

    /// Presses the person made, without the mouse's own extras.
    func count(_ button: Int) -> Int { (pressed[button] ?? 0) - (extra[button] ?? 0) }
}

// MARK: - wheel

/// Notices a wheel that slips one step backwards in the middle of a roll.
struct WheelProbe {
    private(set) var up = 0
    private(set) var down = 0
    private(set) var slips = 0
    private var recent: [(up: Bool, t: Double)] = []

    var total: Int { up + down }
    /// One slip can be a finger. Two are the wheel.
    var bad: Bool { slips > 1 }

    /// Two steps the same way have to come first, so someone wiggling the wheel doesn't look like a fault.
    mutating func step(up goesUp: Bool, at t: Double) {
        if goesUp { up += 1 } else { down += 1 }
        recent.append((goesUp, t))
        if recent.count > 4 { recent.removeFirst() }
        guard recent.count == 4 else { return }
        let w = recent
        if w[0].up == w[1].up && w[2].up != w[1].up && w[3].up == w[1].up && w[3].t - w[1].t < 250 {
            slips += 1
            recent = [w[3]]
        }
    }
}

// MARK: - grade

enum Grade: String, CaseIterable {
    case aPlus = "A+", a = "A", b = "B", c = "C", d = "D", f = "F"

    /// Speed sets the grade. A button that counts one click twice, or a wheel that slips, drops it one letter each.
    static func of(rate: Int, wornButton: Bool, badWheel: Bool) -> Grade? {
        guard rate > 0 else { return nil }
        var step = rate >= 2000 ? 0 : rate >= 900 ? 1 : rate >= 450 ? 2 : rate >= 200 ? 3 : rate >= 110 ? 4 : 5
        if wornButton { step += 1 }
        if badWheel { step += 1 }
        return allCases[min(5, step)]
    }

    var article: String { self == .aPlus || self == .a || self == .f ? "an" : "a" }
}

/// Where a speed sits on the scale: Slow, Basic, Good, Great, Overkill.
enum Tier: Int, CaseIterable {
    case slow, basic, good, great, overkill

    init(rate: Int) { self = rate >= 2000 ? .overkill : rate >= 900 ? .great : rate >= 450 ? .good : rate >= 110 ? .basic : .slow }

    var name: String { ["Slow", "Basic", "Good", "Great", "Overkill"][rawValue] }
    var mark: String { ["60", "125", "500", "1,000", "2,000+"][rawValue] }
    var markValue: Int { [60, 125, 500, 1000, 2000][rawValue] }
}
