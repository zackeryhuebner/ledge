import SwiftUI

/// The notch outline: concave corners where it meets the screen edge, convex below.
struct NotchShape: Shape {
    var top: CGFloat
    var bottom: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, bottom) }
        set {
            top = newValue.first
            bottom = newValue.second
        }
    }
    func path(in r: CGRect) -> Path {
        let b = max(0, min(bottom, r.height - top, r.width / 2 - top))
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(
            to: CGPoint(x: r.minX + top, y: r.minY + top), control: CGPoint(x: r.minX + top, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + top, y: r.maxY - b))
        p.addQuadCurve(
            to: CGPoint(x: r.minX + top + b, y: r.maxY), control: CGPoint(x: r.minX + top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top - b, y: r.maxY))
        p.addQuadCurve(
            to: CGPoint(x: r.maxX - top, y: r.maxY - b), control: CGPoint(x: r.maxX - top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top, y: r.minY + top))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - top, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct Blur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

/// Bouncing bars drawn by Core Animation, so they cost the app no CPU.
struct Spectrum: NSViewRepresentable {
    var color: Color
    var playing: Bool
    final class BarsView: NSView {
        private static let heights: [[Double]] = [
            [0.3, 0.9, 0.45, 0.75, 0.3],
            [0.6, 0.35, 1, 0.5, 0.6],
            [0.9, 0.5, 0.3, 0.85, 0.9],
            [0.4, 0.75, 0.55, 0.3, 0.4],
        ]
        var bars: [CALayer] = []
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            for _ in 0..<4 {
                let bar = CALayer()
                bar.cornerRadius = 1.25
                layer?.addSublayer(bar)
                bars.append(bar)
            }
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layout() {
            super.layout()
            for (i, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: 2.5, height: bounds.height)
                bar.position = CGPoint(x: bounds.midX + (CGFloat(i) - 1.5) * 4.5, y: bounds.midY)
            }
        }
        func update(color: NSColor, playing: Bool) {
            for (i, bar) in bars.enumerated() {
                bar.backgroundColor = color.cgColor
                bar.transform = CATransform3DMakeScale(1, 0.25, 1)
                if !playing {
                    bar.removeAllAnimations()
                    continue
                }
                guard bar.animation(forKey: "bounce") == nil else { continue }
                let a = CAKeyframeAnimation(keyPath: "transform.scale.y")
                // Real NSNumbers on purpose. Handing over a Swift [Any] literal here crashed
                // optimized builds as soon as music started.
                a.values = Self.heights[i].map { NSNumber(value: $0) }
                a.duration = [0.95, 1.1, 0.85, 1.25][i]
                a.repeatCount = .infinity
                a.calculationMode = .cubic
                a.isRemovedOnCompletion = false
                bar.add(a, forKey: "bounce")
            }
        }
    }
    func makeNSView(context: Context) -> BarsView { BarsView() }
    func updateNSView(_ v: BarsView, context: Context) { v.update(color: NSColor(color), playing: playing) }
}

struct IconButton: View {
    let icon: String
    var size: CGFloat = 13
    var help = ""
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .frame(width: size * 2, height: size * 2)
                .background(Circle().fill(.white.opacity(hover ? 0.16 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
        .help(help)
        .accessibilityLabel(help.isEmpty ? icon : help)
    }
}

struct PillButton: View {
    let title: String
    var icon: String?
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.system(size: 11.5, weight: .semibold))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(.white.opacity(hover ? 0.24 : 0.14)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    var detail = ""
    var button: String?
    var action: () -> Void = {}
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 22)).foregroundStyle(.white.opacity(0.45))
            Text(title).font(.system(size: 13, weight: .semibold))
            if !detail.isEmpty {
                Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
            }
            if let button { PillButton(title: button, action: action).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension View {
    func card(_ radius: CGFloat = 12) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.white.opacity(0.07)))
    }
}

func clockString(_ seconds: Double) -> String {
    let s = max(0, Int(seconds.rounded(.down)))
    return s >= 3600
        ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
        : String(format: "%d:%02d", s / 60, s % 60)
}
