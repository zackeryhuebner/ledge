import SwiftUI

/// Dot in pixels. Each letter is one square, see `colors` for what they mean.
struct DotSprite {
    let mood: DotState.Mood
    let reaction: DotService.Reaction?
    let dancing: Bool
    let charging: Bool
    let walking: Bool
    let direction: Double
    /// Counts up `framesPerSecond` times a second. Everything moves in whole steps, like an old game.
    let frame: Int

    static let framesPerSecond = 8.0
    static let width = 16

    private static let body = [
        "..cccccccccccc..",
        ".cccccccccccccc.",
        ".ckkkkkkkkkkkkc.",
        ".ckkkkkkkkkkkkc.",
        ".ckkkkkkkkkkkkc.",
        ".ckkkkkkkkkkkkc.",
        ".ckkkkkkkkkkkkc.",
        ".ckkkkkkkkkkkkc.",
        "sccccccccccccccs",
        "scrctccccccscscs",
        ".ssssssssssssss.",
    ]
    private static let standing = ["...ss......ss...", "...ss......ss..."]
    private static let steps = [
        ["...ss......ss...", "..ss........ss.."],
        ["....ss....ss....", "....ss....ss...."],
    ]

    private static let ball = [".gg.", "gwgg", "ggwg", ".gg."]
    private static let carrot = ["..g.g", "...g.", "..oo.", ".oo..", "o...."]
    private static let heart = ["p.p", "ppp", ".p."]
    private static let note = [".ww", ".w.", "ww."]
    private static let zed = ["wwww", "..w.", ".w..", "wwww"]

    private static let colors: [Character: Color] = [
        "c": Color(red: 0.96, green: 0.87, blue: 0.70),
        "s": Color(red: 0.79, green: 0.58, blue: 0.34),
        "k": Color(red: 0.08, green: 0.20, blue: 0.21),
        "a": Color(red: 1.00, green: 0.79, blue: 0.30),
        "r": Color(red: 0.95, green: 0.40, blue: 0.35),
        "t": Color(red: 0.21, green: 0.68, blue: 0.60),
        "g": Color(red: 0.45, green: 0.80, blue: 0.35),
        "o": Color(red: 0.98, green: 0.55, blue: 0.20),
        "p": Color(red: 1.00, green: 0.45, blue: 0.62),
        "w": .white,
    ]

    /// Draws Dot with his feet centered on (0, 0).
    func draw(_ canvas: inout GraphicsContext, pixel: Double) {
        let left = -Self.width / 2
        let asleep = mood == .sleeping && reaction == nil
        let beat = frame / 2 % 2

        var lift = 0
        if walking || dancing { lift = beat }
        if reaction == .playing { lift = [0, 1, 2, 1][frame / 2 % 4] }

        // Asleep he sits down, so no legs
        var legs = asleep ? [] : walking ? Self.steps[beat] : Self.standing
        let jumping = reaction == .playing
        // Bobbing stretches his legs, jumping lifts them off the ground
        if !jumping && !legs.isEmpty { legs = Array(repeating: legs[0], count: lift) + legs }
        let feet = jumping ? -lift : 0
        let top = feet - legs.count - Self.body.count
        put(legs, x: left, y: feet - legs.count, pixel, &canvas)
        put(Self.body, x: left, y: top, pixel, &canvas)
        if charging { put(["g"], x: left + 4, y: top + 9, pixel, &canvas) }
        drawFace(&canvas, x: left, y: top, pixel)

        switch reaction {
        case .playing:
            let bounce = [0, 3, 5, 6, 5, 3][frame % 6]
            put(Self.ball, x: 11, y: -4 - bounce, pixel, &canvas)
        case .eating:
            // Three bites and it's gone
            put(Array(Self.carrot.prefix(5 - frame / 3 % 4)), x: 9, y: -8, pixel, &canvas)
        case .loved:
            put(Self.heart, x: -12, y: top - 1 - beat, pixel, &canvas)
        case nil:
            let rise = frame / 4 % 4
            if asleep { put(Self.zed, x: 9 + rise / 2, y: top - rise, pixel, &canvas) }
            if dancing { put(Self.note, x: -12, y: top - beat, pixel, &canvas) }
        }
    }

    private func drawFace(_ canvas: inout GraphicsContext, x: Int, y: Int, _ pixel: Double) {
        let blinking = frame % 34 == 0
        let look = walking ? Int(direction) : 0
        let eye: [String]
        var drop = 0

        if reaction == .loved || reaction == .playing {
            eye = [".a.", "a.a"]
        } else if reaction == .eating {
            eye = ["aa", "aa"]
        } else if mood == .sleeping || blinking {
            eye = ["aa"]
            drop = 2
        } else if mood == .sleepy || mood == .bored {
            eye = ["aa"]
            drop = 1
        } else {
            eye = ["aa", "aa", "aa"]
        }
        let wide = eye[0].count
        put(eye, x: x + 5 - wide / 2 + look, y: y + 3 + drop, pixel, &canvas)
        put(eye, x: x + (wide == 3 ? 9 : 10) + look, y: y + 3 + drop, pixel, &canvas)

        if reaction == .eating && frame / 2 % 2 == 0 { put(["aa"], x: x + 7, y: y + 6, pixel, &canvas) }
        if reaction == nil && mood == .hungry { put(["aa"], x: x + 7 + look, y: y + 6, pixel, &canvas) }
    }

    private func put(_ rows: [String], x: Int, y: Int, _ pixel: Double, _ canvas: inout GraphicsContext) {
        // One path per color keeps this cheap
        var paths: [Character: Path] = [:]
        for (row, line) in rows.enumerated() {
            for (column, letter) in line.enumerated() where letter != "." {
                let square = CGRect(
                    x: Double(x + column) * pixel, y: Double(y + row) * pixel, width: pixel, height: pixel)
                paths[letter, default: Path()].addRect(square)
            }
        }
        for (letter, path) in paths {
            canvas.fill(
                path, with: .color(Self.colors[letter] ?? .clear), style: FillStyle(antialiased: false))
        }
    }
}
