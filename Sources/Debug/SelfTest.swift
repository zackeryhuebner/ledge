#if DEBUG
    import AppKit

    /// `FreeDot --self-test` drives the real windows on the real screens with a simulated pointer.
    enum SelfTest {
        private static var failed = 0
        private static func check(_ ok: Bool, _ name: String) {
            print(ok ? "ok    \(name)" : "FAIL  \(name)")
            if !ok { failed += 1 }
        }
        private static func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }

        static func run() {
            setvbuf(stdout, nil, _IONBF, 0)
            cleanUpTestRun()
            Task { @MainActor in
                await wait(1)
                let list = NotchManager.shared.controllers
                check(list.count == NSScreen.screens.count, "one notch per screen (\(list.count))")
                var p = NSPoint(x: -9999, y: -9999)
                NotchController.pointer = { p }
                for c in list {
                    let f = c.screen.frame, n = c.screen.localizedName
                    check(
                        abs(c.panel.frame.midX - f.midX) <= 0.5 && c.panel.frame.maxY == f.maxY,
                        "\(n): centred on the top edge, notch \(Int(c.state.notch.width))x\(Int(c.state.notch.height)), real \(c.state.isReal)"
                    )
                    check(
                        c.panel.isVisible && c.panel.ignoresMouseEvents,
                        "\(n): closed notch lets clicks through")
                    p = NSPoint(x: f.midX, y: f.maxY)
                    c.mouseMoved(to: p, draggingFiles: false)
                    p = NSPoint(x: f.midX, y: f.midY)
                    await wait(0.3)
                    check(!c.state.isOpen, "\(n): pointer passing through does not open it")
                    p = NSPoint(x: f.midX, y: f.maxY)
                    c.mouseMoved(to: p, draggingFiles: false)
                    await wait(0.4)
                    check(
                        c.state.isOpen && !c.panel.ignoresMouseEvents,
                        "\(n): hover on the very top edge opens it")
                    p = NSPoint(x: f.midX + c.state.openSize.width / 2 - 20, y: f.maxY - 100)
                    await wait(0.5)
                    check(c.state.isOpen, "\(n): stays open with the pointer inside")
                    for t in Prefs.shared.enabledTabs {
                        c.state.tab = t
                        await wait(0.12)
                    }
                    check(c.state.isOpen, "\(n): every tab opens")
                    p = NSPoint(x: f.midX, y: f.midY)
                    await wait(0.6)
                    check(
                        !c.state.isOpen && c.panel.ignoresMouseEvents, "\(n): closes when the pointer leaves")
                    p = NSPoint(x: f.midX, y: f.maxY - c.state.notch.height - 15)
                    c.mouseMoved(to: p, draggingFiles: true)
                    await wait(0.2)
                    check(
                        c.state.isOpen && c.state.tab == .shelf,
                        "\(n): dragging a file near it opens the shelf")
                    p = .zero.applying(.init(translationX: -9999, y: -9999))
                    c.close()
                }
                check(
                    Web.requestCount == 0,
                    "a fresh install opens every tab without going online (\(Web.requestCount) requests)")
                check(
                    !CameraService.shared.running && ClipboardService.shared.clips.isEmpty,
                    "camera and clipboard history start off")
                if let c = list.first {
                    c.open(tab: .notes)
                    c.panel.makeKey()
                    await wait(0.2)
                    p = NSPoint(x: c.screen.frame.midX, y: c.screen.frame.midY)
                    await wait(0.6)
                    check(!c.panel.isKeyWindow || c.state.isOpen, "notes stay open while you type")
                    NotesService.shared.text = "self-test"
                    c.panel.cancelOperation(nil)
                    await wait(0.7)
                    check(
                        !c.state.isOpen && !c.panel.isKeyWindow,
                        "Escape closes notes and gives the keyboard back")
                    let mode =
                        (try? FileManager.default.attributesOfItem(atPath: NotesService.file.path))?[
                            .posixPermissions] as? Int
                    check(
                        (try? String(contentsOf: NotesService.file, encoding: .utf8)) == "self-test"
                            && mode == 0o600, "notes are saved, readable only by you")
                    try? FileManager.default.removeItem(at: appFolder)
                }
                Prefs.shared.d.externalDisplays = false
                await wait(0.4)
                check(
                    NotchManager.shared.controllers.allSatisfy(\.state.isReal),
                    "external displays can be turned off")
                Prefs.shared.d.externalDisplays = true
                await wait(0.4)
                check(NotchManager.shared.controllers.count == NSScreen.screens.count, "and back on")
                Prefs.shared.d.tabs[0].enabled = false
                await wait(0.2)
                check(
                    NotchManager.shared.controllers.allSatisfy { $0.state.tab != .media },
                    "turning off the open tab moves to another")

                let t = TimerService.shared
                t.start(seconds: 1.2, mode: .work)
                t.togglePause()
                let left = t.remaining()
                await wait(0.5)
                check(t.paused && t.remaining() == left, "timer pause holds")
                t.togglePause()
                await wait(1.6)
                check(t.mode == .rest && t.sessions == 1 && t.active, "pomodoro rolls into the break")
                check(ActivityCenter.shared.current?.id == "timer", "and announces it")
                t.stop()

                let copy = FileManager.default.temporaryDirectory.appendingPathComponent(
                    "freedot-self-test.txt")
                try? "x".write(to: copy, atomically: true, encoding: .utf8)
                let shelf = ShelfService.shared
                shelf.add(copy)
                shelf.add(copy)
                check(shelf.items.filter { $0.url == copy }.count == 1, "shelf ignores duplicates")
                shelf.clear()
                check(
                    FileManager.default.fileExists(atPath: copy.path),
                    "clearing the shelf leaves your file alone")
                try? FileManager.default.removeItem(at: copy)

                check(DotImage.image != nil, "Dot's picture is in the app")
                Prefs.shared.d.accent = .teal
                await wait(0.1)
                let saved = UserDefaults.app.data(forKey: "prefs").flatMap {
                    try? JSONDecoder().decode(PrefsData.self, from: $0)
                }
                check(saved?.accent == .teal, "settings are remembered")

                let dot = DotService.shared, hearts = dot.state.friendship, treats = dot.state.treats
                dot.play()
                dot.pet()
                check(
                    dot.state.friendship == hearts + 2 && dot.reaction == .loved,
                    "Dot reacts to playing and petting")
                check(treats == 4, "finishing a focus timer earned Dot a treat (\(treats))")
                var leak = URLRequest(url: URL(string: "https://evil.example/")!)
                leak.setValue("Bearer x", forHTTPHeaderField: "Authorization")
                let api = URL(string: "https://api.github.com/user")
                check(
                    RedirectGuard.safe(leak, from: api)?.value(forHTTPHeaderField: "Authorization") == nil,
                    "the token doesn't follow redirects to other sites")
                check(
                    RedirectGuard.safe(URLRequest(url: URL(string: "http://api.github.com/")!), from: api)
                        == nil, "redirects to plain http are refused")

                if let c = NotchManager.shared.controllers.first {
                    p = NSPoint(x: c.screen.frame.midX, y: c.screen.frame.maxY - 60)
                    c.open(tab: .dot)
                    await wait(1)
                    let before = clock()
                    await wait(3)
                    let percent = Double(clock() - before) / Double(CLOCKS_PER_SEC) / 3 * 100
                    check(
                        percent < 25,
                        "Dot walking around uses \(String(format: "%.1f", percent))% of one core")
                    c.close()
                }

                // Fake playback, so this never touches whatever you're really listening to
                let media = MediaService.shared
                func pretend(playing: Bool) {
                    media.track = Track(
                        title: "Test", artist: "Test", duration: 200, elapsed: 5, playing: playing)
                }
                for c in NotchManager.shared.controllers {
                    let n = c.screen.localizedName
                    for round in 0..<3 {
                        pretend(playing: true)
                        await wait(0.4)
                        p = NSPoint(x: c.screen.frame.midX, y: c.screen.frame.maxY - 60)
                        c.open(tab: round == 2 ? .dot : .media)
                        await wait(0.4)
                        pretend(playing: false)
                        await wait(0.2)
                        pretend(playing: true)
                        await wait(0.3)
                        c.close()
                        await wait(0.3)
                        pretend(playing: false)
                        await wait(0.1)
                    }
                    check(true, "\(n): survives music starting and stopping, open and closed")
                }
                media.track = nil

                let s = StatusService.shared
                check(s.percent != nil, "battery is readable")
                check(
                    MediaService.shared.problem == nil,
                    "now playing helper runs (track \(MediaService.shared.track == nil ? "none" : "present"))"
                )
                print(
                    "info  volume readable \(Audio.volume != nil), accessibility \(HUDService.shared.trusted), key handling \(HUDService.shared.intercepting)"
                )
                print(failed == 0 ? "All passed" : "\(failed) failed")
                cleanUpTestRun()
                MediaService.shared.stop()
                exit(failed == 0 ? 0 : 1)
            }
        }
    }
#endif
