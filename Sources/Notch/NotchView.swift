import SwiftUI
import UniformTypeIdentifiers

struct NotchView: View {
    @ObservedObject var state: NotchState
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var media = MediaService.shared
    @ObservedObject var activity = ActivityCenter.shared
    @ObservedObject var timer = TimerService.shared
    @ObservedObject var status = StatusService.shared
    @Namespace private var space

    private var accent: Color { prefs.d.accent == .artwork ? media.artColor : prefs.d.accent.color }
    private var spring: Animation {
        .spring(
            response: (state.isOpen ? 0.42 : 0.36) / prefs.d.animationSpeed,
            dampingFraction: state.isOpen ? 0.78 : 0.9)
    }

    var body: some View {
        let size = state.isOpen ? state.openSize : state.closedSize
        let shape = NotchShape(top: state.isOpen ? 12 : 6, bottom: state.isOpen ? prefs.d.cornerRadius : 10)
        ZStack(alignment: .top) {
            background
            if state.isOpen {
                OpenView(state: state, accent: accent, space: space)
                    .frame(width: state.openSize.width, height: state.openSize.height)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.86, anchor: .top)).animation(
                                spring.delay(0.05)),
                            removal: .opacity.animation(.easeOut(duration: 0.1))))
            } else {
                ClosedView(state: state, accent: accent, space: space)
                    .frame(width: size.width, height: size.height)
                    .transition(.opacity.animation(.easeOut(duration: 0.15)))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        .shadow(color: .black.opacity(state.isOpen && prefs.d.shadow ? 0.55 : 0), radius: 14, y: 5)
        .foregroundStyle(.white)
        .tint(accent)
        .environment(\.colorScheme, .dark)
        .onDrop(of: [.fileURL, .image], isTargeted: $state.dropTargeted) { ShelfService.shared.accept($0) }
        .animation(spring, value: state.isOpen)
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: state.closedSize)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: state.tab)
        .onChange(of: state.dropTargeted) { _, on in
            if on && prefs.enabledTabs.contains(.shelf) { state.tab = .shelf }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
    }

    @ViewBuilder private var background: some View {
        // Closed, it must match the hardware notch, so it is always black.
        if !state.isOpen || prefs.d.background == .black {
            Color.black
        } else if prefs.d.background == .glass {
            ZStack {
                Blur()
                LinearGradient(colors: [.black, .black.opacity(0.35)], startPoint: .top, endPoint: .center)
            }
        } else {
            ZStack {
                Color.black
                LinearGradient(colors: [.clear, accent.opacity(0.34)], startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

// MARK: Closed

struct ClosedView: View {
    @ObservedObject var state: NotchState
    let accent: Color
    let space: Namespace.ID
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var media = MediaService.shared
    @ObservedObject private var activity = ActivityCenter.shared
    @ObservedObject private var timer = TimerService.shared
    @ObservedObject private var status = StatusService.shared

    var body: some View {
        HStack(spacing: 0) {
            left.frame(width: state.wing, height: state.notch.height)
            Spacer(minLength: 0)
            right.frame(width: state.wing, height: state.notch.height)
        }
    }

    @ViewBuilder private var left: some View {
        if let a = activity.current {
            Image(systemName: a.icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(a.tint)
                .contentTransition(.symbolEffect(.replace))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16)
        } else if prefs.d.timerActivity && timer.active {
            Image(
                systemName: timer.paused
                    ? "pause.fill" : timer.mode == .rest ? "cup.and.saucer.fill" : "timer"
            )
            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.orange)
        } else if prefs.d.mediaActivity && media.track?.playing == true {
            Artwork(image: media.artwork, radius: 5).frame(width: 20, height: 20).matchedGeometryEffect(
                id: "art", in: space
            ).padding(.leading, 6)
        } else if state.wing > 0 {
            dots
        }
    }

    @ViewBuilder private var right: some View {
        if let a = activity.current {
            switch a.kind {
            case .level(let v):
                Capsule().fill(.white.opacity(0.2)).frame(width: 74, height: 5)
                    .overlay(alignment: .leading) {
                        Capsule().fill(a.tint).frame(width: max(0, 74 * v), height: 5).animation(
                            .easeOut(duration: 0.12), value: v)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 16)
            case .text(let s):
                Text(s).font(.system(size: 12, weight: .semibold)).foregroundStyle(a.tint).lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 14)
            }
        } else if prefs.d.timerActivity && timer.active {
            TimelineView(.periodic(from: .now, by: 1)) { c in
                Text(clockString(timer.remaining(at: c.date).rounded(.up))).font(
                    .system(size: 12, weight: .semibold).monospacedDigit()
                ).foregroundStyle(.orange)
            }
        } else if prefs.d.mediaActivity && media.track?.playing == true {
            Spectrum(color: accent, playing: true).frame(width: 20, height: 13).padding(.trailing, 6)
        }
    }

    private var dots: some View {
        HStack(spacing: 4) {
            if status.cameraInUse { Circle().fill(.green).frame(width: 6, height: 6) }
            if status.micInUse { Circle().fill(.orange).frame(width: 6, height: 6) }
        }
    }
}

struct Artwork: View {
    let image: NSImage?
    let radius: CGFloat
    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Color.white.opacity(0.12)
                Image(systemName: "music.note").foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: Open

struct OpenView: View {
    @ObservedObject var state: NotchState
    let accent: Color
    let space: Namespace.ID
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var status = StatusService.shared

    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: state.notch.height)
            Group {
                switch state.tab {
                case .media: MediaTab(accent: accent, space: space)
                case .shelf: ShelfTab(targeted: state.dropTargeted)
                case .calendar: CalendarTab(accent: accent)
                case .clipboard: ClipboardTab()
                case .timer: TimerTab()
                case .stats: StatsTab()
                case .github: GitHubTab()
                case .news: NewsTab(accent: accent)
                case .mirror: MirrorTab()
                case .weather: WeatherTab()
                case .notes: NotesTab()
                case .dot: DotTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 28).padding(.top, 10).padding(.bottom, 16)
            .id(state.tab)
            .transition(.opacity)
        }
    }

    private var header: some View {
        let side = (state.openSize.width - state.notch.width) / 2
        let tabs = prefs.enabledTabs
        return HStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(tabs) { t in
                    TabButton(
                        tab: t, selected: t == state.tab,
                        width: min(27, (side - 26) / CGFloat(max(1, tabs.count)))
                    ) { state.tab = t }
                }
            }
            .padding(.leading, 20).frame(width: side, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                if status.cameraInUse {
                    Image(systemName: "video.fill").foregroundStyle(.green).help("Camera in use")
                }
                if status.micInUse {
                    Image(systemName: "mic.fill").foregroundStyle(.orange).help("Microphone in use")
                }
                if let p = status.percent {
                    HStack(spacing: 3) {
                        Text("\(p)%").monospacedDigit()
                        Image(
                            systemName: status.charging
                                ? "battery.100percent.bolt" : StatusService.batteryIcon(p)
                        )
                        .foregroundStyle(status.pluggedIn ? .green : p <= 20 ? .red : .white)
                    }
                }
                IconButton(icon: "gearshape.fill", size: 11, help: "Settings") { SettingsWindow.show() }
            }
            .font(.system(size: 11, weight: .medium))
            .padding(.trailing, 20).frame(width: side, alignment: .trailing)
        }
    }
}

struct TabButton: View {
    let tab: TabID, selected: Bool, width: CGFloat
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: tab.icon).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(selected ? 1 : hover ? 0.8 : 0.45))
                .frame(width: width, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 7).fill(.white.opacity(selected ? 0.18 : 0)).padding(
                        .horizontal, 0.5)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }.help(tab.title).accessibilityLabel(tab.title)
    }
}
