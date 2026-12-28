import SwiftUI
import Combine

/// Per-screen state: is this notch open, and which tab is showing.
final class NotchState: ObservableObject {
    @Published var isOpen = false
    @Published var tab: TabID = .media
    @Published var dropTargeted = false
    let notch: CGSize
    let isReal: Bool
    let maxWidth: CGFloat
    init(notch: CGSize, isReal: Bool, maxWidth: CGFloat) {
        self.notch = notch
        self.isReal = isReal
        self.maxWidth = maxWidth
    }

    /// Room the closed notch needs on each side for live content.
    var wing: CGFloat {
        let p = Prefs.shared.d
        if let a = ActivityCenter.shared.current { if case .level = a.kind { return 104 } else { return 92 } }
        if p.timerActivity && TimerService.shared.active { return 58 }
        if p.mediaActivity && MediaService.shared.track?.playing == true { return 36 }
        if p.privacyDots && (StatusService.shared.cameraInUse || StatusService.shared.micInUse) { return 24 }
        return 0
    }
    var closedSize: CGSize { CGSize(width: notch.width + wing * 2, height: notch.height) }
    var openSize: CGSize {
        let p = Prefs.shared.d
        return CGSize(width: min(CGFloat(p.width), maxWidth), height: CGFloat(p.height))
    }
}

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var onEscape: () -> Void = {}
    override func cancelOperation(_ sender: Any?) { onEscape() }
    // AppKit would otherwise push the panel down below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Lets the first click on the panel act on a control instead of only focusing it.
final class FirstClickHostingView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class NotchController {
    let screen: NSScreen
    let state: NotchState
    let panel: NotchPanel
    private var openWork: DispatchWorkItem?
    private var leaveTimer: Timer?
    private var outsideSince: Date?
    static let margin: CGFloat = 40
    /// Replaced by the self-test.
    static var pointer: () -> NSPoint = { NSEvent.mouseLocation }

    init(screen: NSScreen) {
        self.screen = screen
        let real = screen.safeAreaInsets.top > 0
        var size = CGSize(width: 185, height: min(32, max(24, screen.frame.maxY - screen.visibleFrame.maxY)))
        if real, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            size = CGSize(width: r.minX - l.maxX, height: screen.safeAreaInsets.top)
        }
        state = NotchState(notch: size, isReal: real, maxWidth: screen.frame.width - 80)
        state.tab = Prefs.shared.enabledTabs.first ?? .media

        panel = NotchPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        panel.ignoresMouseEvents = true
        panel.contentView = FirstClickHostingView(rootView: NotchView(state: state))
        panel.onEscape = { [weak self] in self?.close() }
        applyPrefs()
        panel.orderFrontRegardless()
    }

    func applyPrefs() {
        var behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        behavior.insert(Prefs.shared.d.showInFullScreen ? .fullScreenAuxiliary : .fullScreenNone)
        panel.collectionBehavior = behavior
        let open = state.openSize, m = Self.margin
        let frame = NSRect(
            x: screen.frame.midX - open.width / 2 - m, y: screen.frame.maxY - open.height - m,
            width: open.width + m * 2, height: open.height + m)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if !Prefs.shared.enabledTabs.contains(state.tab) {
            state.tab = Prefs.shared.enabledTabs.first ?? .media
        }
    }

    func remove() {
        openWork?.cancel()
        leaveTimer?.invalidate()
        if state.isOpen && state.tab == .mirror { CameraService.shared.stop() }
        panel.orderOut(nil)
        panel.contentView = nil
    }

    private func rect(_ size: CGSize, slack: CGFloat) -> NSRect {
        // Reaches past the top edge because the pointer stops exactly on it.
        NSRect(
            x: screen.frame.midX - size.width / 2 - slack, y: screen.frame.maxY - size.height - slack,
            width: size.width + slack * 2, height: size.height + slack + 10)
    }

    func mouseMoved(to p: NSPoint, draggingFiles: Bool) {
        guard !state.isOpen else { return }
        // Give file drags a bigger target than the pointer needs.
        guard rect(state.closedSize, slack: draggingFiles ? 24 : 0).contains(p) else {
            openWork?.cancel()
            openWork = nil
            return
        }
        guard openWork == nil else { return }
        // A plain drag (window, text selection) passing by should not open it.
        if !draggingFiles && NSEvent.pressedMouseButtons != 0 { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.openWork = nil
            guard draggingFiles || self.rect(self.state.closedSize, slack: 0).contains(Self.pointer()) else {
                return
            }
            self.open(tab: draggingFiles && Prefs.shared.enabledTabs.contains(.shelf) ? .shelf : nil)
        }
        openWork = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + (draggingFiles ? 0 : Prefs.shared.d.hoverDelay), execute: work)
    }

    func open(tab: TabID? = nil) {
        if let tab { state.tab = tab }
        guard !state.isOpen else { return }
        panel.ignoresMouseEvents = false
        state.isOpen = true
        outsideSince = nil
        if Prefs.shared.d.haptics {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in self?.checkLeave() }
        RunLoop.main.add(t, forMode: .common)
        leaveTimer = t
    }

    func close() {
        leaveTimer?.invalidate()
        leaveTimer = nil
        panel.ignoresMouseEvents = true
        state.isOpen = false
        state.dropTargeted = false
        NotesService.shared.flush()
        // Typing in Notes made this panel key. Hand the keyboard back to the app in front.
        if panel.isKeyWindow {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self, !self.state.isOpen, self.panel.isKeyWindow else { return }
                self.panel.orderOut(nil)
                self.panel.orderFrontRegardless()
            }
        }
    }

    private func checkLeave() {
        // Don't vanish mid-sentence: while typing in Notes, wait for a click elsewhere or Escape.
        if state.tab == .notes && panel.isKeyWindow {
            outsideSince = nil
            return
        }
        // Stay open while a button is held, so drags out of the shelf survive.
        if rect(state.openSize, slack: 8).contains(Self.pointer()) || NSEvent.pressedMouseButtons != 0 {
            outsideSince = nil
            return
        }
        if let since = outsideSince {
            if Date().timeIntervalSince(since) > 0.18 { close() }
        } else {
            outsideSince = Date()
        }
    }
}

final class NotchManager {
    static let shared = NotchManager()
    private(set) var controllers: [NotchController] = []
    private var monitors: [Any] = []
    private var bag: Set<AnyCancellable> = []
    private var dragCount = 0

    func start() {
        rebuild()
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main).sink { [weak self] _ in
                self?.rebuild()
            }.store(in: &bag)
        Prefs.shared.$d.removeDuplicates().dropFirst().receive(on: RunLoop.main).sink { [weak self] d in
            guard let self else { return }
            if self.wantedScreens().count != self.controllers.count {
                self.rebuild()
            } else {
                self.controllers.forEach { $0.applyPrefs() }
            }
        }.store(in: &bag)

        dragCount = NSPasteboard(name: .drag).changeCount
        let handler: (NSEvent) -> Void = { [weak self] e in self?.pointer(e) }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handler) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(
            matching: mask,
            handler: {
                handler($0)
                return $0
            })
        {
            monitors.append(m)
        }
    }

    private func pointer(_ e: NSEvent) {
        if e.type == .leftMouseDown {
            dragCount = NSPasteboard(name: .drag).changeCount
            return
        }
        let p = NotchController.pointer()
        var files = false
        // Only look at the drag pasteboard near the top edge, where it matters.
        if e.type == .leftMouseDragged,
            controllers.contains(where: {
                $0.screen.frame.insetBy(dx: 0, dy: -10).contains(p) && $0.screen.frame.maxY - p.y < 80
            })
        {
            let board = NSPasteboard(name: .drag)
            files =
                board.changeCount != dragCount && board.availableType(from: [.fileURL, .png, .tiff]) != nil
        }
        controllers.forEach { $0.mouseMoved(to: p, draggingFiles: files) }
    }

    private func wantedScreens() -> [NSScreen] {
        let all = NSScreen.screens
        guard !Prefs.shared.d.externalDisplays else { return all }
        let builtIn = all.filter { $0.safeAreaInsets.top > 0 }
        return builtIn.isEmpty ? Array(all.prefix(1)) : builtIn
    }

    private func rebuild() {
        controllers.forEach { $0.remove() }
        controllers = wantedScreens().map(NotchController.init)
    }
}
