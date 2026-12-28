import SwiftUI

struct DotTab: View {
    @ObservedObject private var dot = DotService.shared
    @ObservedObject private var media = MediaService.shared
    @ObservedObject private var status = StatusService.shared

    var body: some View {
        HStack(spacing: 14) {
            DotStage(
                mood: dot.state.mood, reaction: dot.reaction, dancing: isDancing,
                charging: status.charging, line: line
            )
            .contentShape(Rectangle())
            .onTapGesture { dot.pet() }
            .help("Click to pet Dot")

            stats.frame(width: 112)
        }
        .onAppear { dot.catchUp() }
    }

    private var stats: some View {
        VStack(spacing: 9) {
            HStack {
                Label("\(dot.state.friendship)", systemImage: "heart.fill")
                    .foregroundStyle(.pink)
                    .help("Friendship")
                Spacer()
                Label("\(dot.state.treats)", systemImage: "star.fill")
                    .foregroundStyle(.yellow)
                    .help("Treats. Finish a focus timer to earn one.")
            }
            .font(.system(size: 11, weight: .semibold))
            .labelStyle(TightLabel())

            bar("Food", "fork.knife", dot.state.food, .orange)
            bar("Fun", "gamecontroller.fill", dot.state.fun, .teal)
            bar("Energy", "bolt.fill", dot.state.energy, .yellow)
            Spacer(minLength: 0)

            HStack(spacing: 0) {
                IconButton(icon: "carrot.fill", size: 12, help: "Snack") { dot.snack() }
                Spacer(minLength: 0)
                IconButton(icon: "star.fill", size: 12, help: "Give a treat") { dot.treat() }
                    .disabled(dot.state.treats == 0)
                    .opacity(dot.state.treats == 0 ? 0.35 : 1)
                Spacer(minLength: 0)
                IconButton(icon: "tennisball.fill", size: 12, help: "Play") { dot.play() }
                Spacer(minLength: 0)
                IconButton(
                    icon: dot.state.asleep ? "sun.max.fill" : "moon.fill", size: 12,
                    help: dot.state.asleep ? "Wake up" : "Nap"
                ) {
                    dot.toggleNap()
                }
            }
        }
    }

    private var isDancing: Bool { media.track?.playing == true && dot.state.mood == .happy }

    private var line: String {
        switch dot.reaction {
        case .eating: return "Yum!"
        case .playing: return "Again, again!"
        case .loved: return "Hehe"
        case nil: break
        }
        switch dot.state.mood {
        case .happy: return isDancing ? "Love this song" : "Hi!"
        case .hungry: return "Snack?"
        case .bored: return "Wanna play?"
        case .sleepy: return "Getting sleepy"
        case .sleeping: return ""
        }
    }

    private func bar(_ title: String, _ icon: String, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 14)
            HStack(spacing: 2) {
                ForEach(0..<8, id: \.self) { i in
                    Rectangle()
                        .fill(Double(i) < (value * 8).rounded() ? color : .white.opacity(0.12))
                        .frame(height: 7)
                }
            }
        }
        .help(title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon
            configuration.title
        }
    }
}

/// The wide area Dot wanders around in.
struct DotStage: View {
    let mood: DotState.Mood
    let reaction: DotService.Reaction?
    let dancing: Bool
    let charging: Bool
    let line: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Stopping for a nap or a snack pauses his walk, so he carries on from the same spot.
    @State private var stoppedAt: Date?
    @State private var timeStopped = 0.0

    private var staysPut: Bool { reaction != nil || mood == .sleeping }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1 / DotSprite.framesPerSecond)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let walkTime = (stoppedAt?.timeIntervalSinceReferenceDate ?? time) - timeStopped
            Canvas { canvas, size in
                draw(&canvas, size, time: reduceMotion ? 1 : time, walkTime: reduceMotion ? 1 : walkTime)
            }
        }
        .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.05)))
        .onAppear { if staysPut { stoppedAt = Date() } }
        .onChange(of: staysPut) { _, stop in
            if stop {
                stoppedAt = Date()
            } else if let since = stoppedAt {
                timeStopped += Date().timeIntervalSince(since)
                stoppedAt = nil
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Dot")
        .accessibilityValue(line)
    }

    private func draw(_ canvas: inout GraphicsContext, _ size: CGSize, time: Double, walkTime: Double) {
        // Whole points only, so the pixels stay crisp
        let pixel = max(3, ((size.height - 24) / 21).rounded(.down))
        let margin = Double(DotSprite.width) / 2 * pixel + 24
        // He drags his feet when he's tired or bored
        let slow = mood == .sleepy || mood == .bored || mood == .hungry
        let walk = DotWalk.at(walkTime, crossing: slow ? 14 : 9)
        let x = snap(margin + (size.width - margin * 2) * walk.x, to: pixel)
        let ground = snap(size.height - pixel * 3, to: pixel)
        let walking = walk.isWalking && !staysPut && !reduceMotion
        drawGround(&canvas, y: ground, width: size.width, pixel: pixel)

        var dot = canvas
        dot.translateBy(x: x, y: ground)
        DotSprite(
            mood: mood, reaction: reaction, dancing: dancing && !walking, charging: charging,
            walking: walking, direction: walk.direction, frame: Int(time * DotSprite.framesPerSecond)
        ).draw(&dot, pixel: pixel)

        // He talks when he stops, not while he's walking
        if !line.isEmpty && !walking {
            let side = x > size.width * 0.6 ? -1.0 : 1.0
            drawBubble(
                &canvas, beside: CGPoint(x: x + side * pixel * 11, y: ground - pixel * 12), side: side,
                pixel: pixel)
        }
    }

    private func drawGround(_ canvas: inout GraphicsContext, y: Double, width: Double, pixel: Double) {
        var line = Path()
        line.addRect(CGRect(x: pixel * 2, y: y, width: width - pixel * 4, height: pixel / 2))
        // A few loose pixels underneath so it reads as ground
        for i in 0..<Int(width / (pixel * 9)) {
            let x = pixel * Double(4 + i * 9 + i * i % 4)
            line.addRect(CGRect(x: x, y: y + pixel, width: pixel, height: pixel / 2))
        }
        canvas.fill(line, with: .color(.white.opacity(0.2)), style: FillStyle(antialiased: false))
    }

    private func drawBubble(
        _ canvas: inout GraphicsContext, beside point: CGPoint, side: Double, pixel: Double
    ) {
        let font = Font.system(size: 11, weight: .bold, design: .monospaced)
        let text = canvas.resolve(Text(line).font(font).foregroundColor(.black))
        let size = text.measure(in: CGSize(width: 180, height: 30))
        let step = pixel / 2
        let box = CGRect(
            x: side > 0 ? point.x : point.x - size.width - 16, y: point.y - size.height / 2 - 4,
            width: size.width + 16, height: size.height + 8)

        // Square corners with a notch cut out, plus a little tail
        var shape = Path()
        shape.addRect(box.insetBy(dx: step, dy: 0))
        shape.addRect(box.insetBy(dx: 0, dy: step))
        shape.addRect(
            CGRect(
                x: side > 0 ? box.minX - step : box.maxX, y: box.midY - step, width: step, height: step * 2))
        canvas.fill(shape, with: .color(.white), style: FillStyle(antialiased: false))
        canvas.draw(text, at: CGPoint(x: box.midX, y: box.midY))
    }

    private func snap(_ value: Double, to pixel: Double) -> Double { (value / pixel).rounded() * pixel }
}
