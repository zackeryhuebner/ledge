import Foundation

/// How Dot is doing. Everything here is plain math so it's easy to test.
struct DotState: Codable, Equatable {
    var food = 0.8
    var fun = 0.8
    var energy = 0.9
    var treats = 3
    var friendship = 0
    var asleep = false
    var updated = Date()

    enum Mood { case happy, hungry, bored, sleepy, sleeping }

    // Dot never drops below this, so there's no way to be a bad owner.
    static let lowest = 0.2

    var mood: Mood {
        if asleep { return .sleeping }
        if energy < 0.35 { return .sleepy }
        if food < 0.4 { return .hungry }
        if fun < 0.4 { return .bored }
        return .happy
    }

    /// Works out what happened since last time, so nothing has to run in the background.
    func caughtUp(to now: Date) -> DotState {
        var next = self
        var hours = max(0, now.timeIntervalSince(updated) / 3600)
        next.updated = max(now, updated)

        if asleep {
            // A full nap takes about an hour, then Dot wakes up by itself.
            let untilAwake = (1 - energy) / 0.8
            if hours < untilAwake {
                next.energy += hours * 0.8
                hours = 0
            } else {
                next.energy = 1
                next.asleep = false
                hours -= untilAwake
            }
        }
        next.food = max(min(food, Self.lowest), next.food - hours * 0.07)
        next.fun = max(min(fun, Self.lowest), next.fun - hours * 0.09)
        next.energy = max(min(next.energy, Self.lowest), next.energy - hours * 0.05)
        return next
    }

    mutating func snack() {
        food = min(1, food + 0.25)
    }

    mutating func giveTreat() {
        guard treats > 0 else { return }
        treats -= 1
        food = min(1, food + 0.3)
        fun = min(1, fun + 0.3)
        friendship += 3
    }

    mutating func play() {
        fun = min(1, fun + 0.35)
        energy = max(Self.lowest, energy - 0.08)
        friendship += 1
    }

    mutating func pet() {
        fun = min(1, fun + 0.05)
        friendship += 1
    }
}

/// Where Dot is on his stage. Worked out from the clock, so there's nothing to keep track of.
struct DotWalk: Equatable {
    var x: Double  // 0 is the left end, 1 is the right
    var direction: Double  // -1 left, 1 right
    var isWalking: Bool

    static let stretch = 9.0  // seconds between picking new spots

    /// `crossing` is how many seconds it takes to walk the whole stage.
    static func at(_ time: Double, crossing: Double) -> DotWalk {
        let turn = Int((time / stretch).rounded(.down))
        let from = spot(turn), to = spot(turn + 1)
        let elapsed = time - Double(turn) * stretch
        let needed = min(stretch, abs(to - from) * crossing)
        let progress = needed > 0 ? min(1, elapsed / needed) : 1
        return DotWalk(
            x: from + (to - from) * progress, direction: to >= from ? 1 : -1, isWalking: progress < 1)
    }

    /// A random looking spot that's always the same for the same turn.
    private static func spot(_ turn: Int) -> Double {
        let value = sin(Double(turn % 10_000) * 12.9898) * 43758.5453
        return value - value.rounded(.down)
    }
}
