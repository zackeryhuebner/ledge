import SwiftUI

struct Sparkline: View {
    let values: [Double], color: Color
    var ceiling: Double?
    var body: some View {
        Canvas { ctx, size in
            guard values.count > 1 else { return }
            let top = ceiling ?? max(values.max() ?? 1, 1024)
            let step = size.width / 59, start = size.width - CGFloat(values.count - 1) * step
            var line = Path()
            for (i, v) in values.enumerated() {
                let p = CGPoint(
                    x: start + CGFloat(i) * step,
                    y: size.height - 1 - CGFloat(min(1, v / top)) * (size.height - 3))
                if i == 0 { line.move(to: p) } else { line.addLine(to: p) }
            }
            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: start, y: size.height))
            fill.closeSubpath()
            ctx.fill(
                fill,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.4), color.opacity(0.02)]), startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(line, with: .color(color), lineWidth: 1.5)
        }
    }
}

struct StatsTab: View {
    @ObservedObject private var s = StatsService.shared
    var body: some View {
        HStack(spacing: 10) {
            tile(
                "CPU", "cpu", s.cpu.last.map { "\(Int(($0 * 100).rounded()))%" } ?? "–",
                ProcessInfo.processInfo.activeProcessorCount.description + " cores"
            ) { Sparkline(values: s.cpu, color: .green, ceiling: 1) }
            tile("Memory", "memorychip", bytes(s.usedMemory, .memory), "of " + bytes(s.totalMemory, .memory))
            { Sparkline(values: s.memory, color: .blue, ceiling: 1) }
            tile(
                "Network", "arrow.up.arrow.down", "↓ " + bytes(s.down.last ?? 0) + "/s",
                "↑ " + bytes(s.up.last ?? 0) + "/s"
            ) { Sparkline(values: s.down, color: .purple) }
            tile("Disk", "internaldrive", bytes(s.diskFree), "free of " + bytes(s.diskTotal)) {
                VStack {
                    Spacer()
                    Capsule().fill(.white.opacity(0.14)).frame(height: 7).overlay {
                        GeometryReader { g in
                            Capsule().fill(.orange).frame(
                                width: g.size.width * max(0, min(1, 1 - s.diskFree / s.diskTotal)))
                        }
                    }
                    Spacer()
                }
            }
        }
        .onAppear { s.appear() }.onDisappear { s.disappear() }
    }
    private func bytes(_ v: Double, _ style: ByteCountFormatStyle.Style = .file) -> String {
        v < 1000 ? "\(Int(v)) B" : Int64(v).formatted(.byteCount(style: style))
    }
    private func tile<C: View>(
        _ title: String, _ icon: String, _ value: String, _ detail: String, @ViewBuilder chart: () -> C
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: icon).font(.system(size: 11, weight: .medium)).foregroundStyle(
                .white.opacity(0.6))
            Text(value).font(.system(size: 18, weight: .bold).monospacedDigit()).lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(detail).font(.system(size: 10).monospacedDigit()).foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
            chart().frame(maxHeight: .infinity)
        }.padding(11).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).card()
    }
}
