import SwiftUI

struct TimerTab: View {
    @ObservedObject private var timer = TimerService.shared
    @ObservedObject private var prefs = Prefs.shared
    var body: some View {
        if timer.active {
            HStack(spacing: 30) {
                TimelineView(.periodic(from: .now, by: 0.5)) { c in
                    let left = timer.remaining(at: c.date)
                    ZStack {
                        Circle().stroke(.white.opacity(0.12), lineWidth: 8)
                        Circle().trim(from: 0, to: timer.total > 0 ? left / timer.total : 0).stroke(
                            .orange, style: StrokeStyle(lineWidth: 8, lineCap: .round)
                        ).rotationEffect(.degrees(-90))
                        Text(clockString(left.rounded(.up))).font(
                            .system(size: 24, weight: .bold).monospacedDigit()
                        ).minimumScaleFactor(0.6).padding(14)
                    }
                }.aspectRatio(1, contentMode: .fit).padding(4)
                VStack(alignment: .leading, spacing: 10) {
                    Text(timer.label).font(.system(size: 17, weight: .bold))
                    if timer.mode != .countdown {
                        Text("\(timer.sessions) session\(timer.sessions == 1 ? "" : "s") done").font(
                            .system(size: 12)
                        ).foregroundStyle(.white.opacity(0.6))
                    }
                    HStack {
                        PillButton(
                            title: timer.paused ? "Resume" : "Pause",
                            icon: timer.paused ? "play.fill" : "pause.fill"
                        ) { timer.togglePause() }
                        PillButton(title: "+1 min") { timer.addMinute() }
                        PillButton(title: "Stop", icon: "stop.fill") { timer.stop() }
                    }
                }
            }
        } else {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    ForEach([1, 5, 10, 15, 30, 60], id: \.self) { m in
                        Button {
                            timer.start(seconds: Double(m) * 60)
                        } label: {
                            VStack(spacing: 0) {
                                Text("\(m)").font(.system(size: 22, weight: .bold))
                                Text("min").font(.system(size: 10)).opacity(0.55)
                            }
                            .frame(maxWidth: .infinity).frame(height: 66).card().contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
                PillButton(
                    title: "Pomodoro  \(prefs.d.workMinutes) / \(prefs.d.breakMinutes)",
                    icon: "brain.head.profile"
                ) { timer.startPomodoro() }
            }
        }
    }
}
