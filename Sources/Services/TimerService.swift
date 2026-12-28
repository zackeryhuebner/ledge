import SwiftUI

final class TimerService: ObservableObject {
    static let shared = TimerService()
    enum Mode: Equatable { case countdown, work, rest }
    @Published private(set) var mode = Mode.countdown
    @Published private(set) var total = 0.0
    @Published private(set) var endsAt: Date?
    @Published private(set) var pausedRemaining: Double?
    @Published private(set) var sessions = 0
    private var finish: Timer?

    var active: Bool { endsAt != nil || pausedRemaining != nil }
    var paused: Bool { pausedRemaining != nil }
    func remaining(at date: Date = Date()) -> Double {
        pausedRemaining ?? max(0, endsAt?.timeIntervalSince(date) ?? 0)
    }
    var label: String { ["Timer", "Focus", "Break"][mode == .countdown ? 0 : mode == .work ? 1 : 2] }

    func start(seconds: Double, mode: Mode = .countdown) {
        self.mode = mode
        total = seconds
        pausedRemaining = nil
        schedule(seconds)
    }
    func startPomodoro() {
        sessions = 0
        start(seconds: Double(Prefs.shared.d.workMinutes) * 60, mode: .work)
    }
    func togglePause() {
        if let left = pausedRemaining {
            pausedRemaining = nil
            schedule(left)
        } else if active {
            pausedRemaining = remaining()
            endsAt = nil
            finish?.invalidate()
        }
    }
    func addMinute() {
        guard active else { return }
        total += 60
        if let left = pausedRemaining { pausedRemaining = left + 60 } else { schedule(remaining() + 60) }
    }
    func stop() {
        finish?.invalidate()
        endsAt = nil
        pausedRemaining = nil
        mode = .countdown
    }

    private func schedule(_ seconds: Double) {
        finish?.invalidate()
        let end = Date().addingTimeInterval(seconds)
        endsAt = end
        let t = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in self?.done() }
        RunLoop.main.add(t, forMode: .common)
        finish = t
    }
    private func done() {
        NSSound(named: "Glass")?.play()
        let message: String
        switch mode {
        case .countdown:
            message = "Time's up"
            stop()
        case .work:
            message = "Break"
            sessions += 1
            DotService.shared.earnTreat()
            start(seconds: Double(Prefs.shared.d.breakMinutes) * 60, mode: .rest)
        case .rest:
            message = "Focus"
            start(seconds: Double(Prefs.shared.d.workMinutes) * 60, mode: .work)
        }
        ActivityCenter.shared.show(
            Activity(id: "timer", icon: "bell.fill", kind: .text(message), tint: .orange, duration: 5))
    }
}
