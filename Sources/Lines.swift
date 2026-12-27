// Lines.swift
// Everything the mouse on the screen says in cheeky mode. The same lines are on the website.

import Foundation

enum Lines: String {
    case start, install, allow, allowed, first, second, third, back, forward, middleButton, wheel, up, down, idle, race, close
    case fast, middle, slow, clean, early, rolled, slips, end, endBad

    var all: [String] {
        switch self {
        case .start: return ["Go on, move yours. I’ll do whatever you do.", "Don’t be shy. I only bite if you ask.", "Press start. You know you want to."]
        case .install: return ["Take me home first.", "I’m not staying in a window.", "Your place or mine? Yours."]
        case .allow: return ["Consent matters.", "I’m not that kind of mouse. Ask first.", "One switch, and I’m all yours."]
        case .allowed: return ["Thanks. Now move me."]
        case .first: return ["Right there.", "Ouch. Do that again.", "Firm. I like that.", "Careful. That’s my good side.", "You know what you like.", "Click it like you mean it.", "Oh, that tickles.", "A little harder next time.", "Again? Somebody’s eager.", "You’ve done this before.", "Well, hello to you too."]
        case .second: return ["Ooh, the right one.", "Exploring, are we?", "Nobody right-clicks on a first date.", "Oh, you went there.", "Very fair. Both sides get some.", "That one’s sensitive.", "Don’t stop on my account.", "Now we’re getting somewhere.", "Two buttons in. Look at you."]
        case .middleButton: return ["The middle one. Nobody ever finds the middle one.", "Ooh, you went for the wheel. Bold.", "That one takes experience."]
        case .back: return ["Back there? Bold move.", "Ooh, a little to the back.", "Didn’t think you’d go there.", "Thumbs work too. Nice."]
        case .forward: return ["Forward. Eager, aren’t we?", "Someone knows their way around.", "Not shy at all, are you?"]
        case .third: return ["Slap it like you mean it."]
        case .wheel: return ["Use your middle finger. I won’t be offended."]
        case .up: return ["Up, up, up.", "Higher. Okay.", "Oh, that’s the spot.", "Keep that rhythm.", "Don’t you dare stop.", "Slower. No, faster."]
        case .down: return ["Deeper. Okay.", "How far down are we going?", "Going down.", "My knees are weak. I don’t have knees.", "Yes. Keep doing that.", "I’m getting dizzy."]
        case .idle: return ["Don’t be shy. Press something.", "It won’t bite. Promise."]
        case .race: return ["Faster.", "Yes, like that.", "Harder. I mean faster.", "Don’t you dare slow down.", "Oh, you’re good at this.", "Somebody never skips finger day.", "Is it getting hot in here?", "Keep going."]
        case .close: return ["Almost there."]
        case .fast: return ["That many times a second? Somebody’s been working out.", "Is it hot in here, or is it just your mouse?", "I need a minute after that.", "Okay, now I’m blushing."]
        case .middle: return ["Not bad. There’s room to grow.", "I’ve had better, but I’ve had worse.", "You’d get a second date. Not a third."]
        case .slow: return ["Hey, it happens. Let’s blame the Bluetooth.", "They say speed isn’t everything. They’re being nice.", "Some mice are growers, not showers."]
        case .clean: return ["Not a single early finish. Impressive self-control.", "Both cheeks are still tingling.", "You can slap me any time.", "Best hands I’ve had all day."]
        case .early: return ["It finished early. Don’t worry, it’s the switch, not you.", "It happens to a lot of mice. We don’t talk about it.", "Maybe it’s time to see other mice."]
        case .rolled: return ["Nobody’s ever rolled me like that.", "Give me a minute. I’m still spinning.", "Same time tomorrow?"]
        case .slips: return ["Whoa, it slipped.", "It gets like that when it’s dirty.", "A little cleaning goes a long way."]
        case .end: return ["Was it good for you?", "Same time next week?", "Call me.", "I’ll keep the memories."]
        case .endBad: return ["It’s the switch, not you.", "We had some good clicks.", "Maybe it’s time to see other mice."]
        }
    }

    private static var decks: [Lines: [String]] = [:]
    private static var last = ""

    /// Every line gets its turn before any of them comes back.
    func deal() -> String {
        var deck = Lines.decks[self] ?? []
        if deck.isEmpty {
            deck = all.shuffled()
            if deck.count > 1 && deck.last == Lines.last { deck.insert(deck.removeLast(), at: 0) }
        }
        let line = deck.removeLast()
        Lines.decks[self] = deck
        Lines.last = line
        return line
    }
}
