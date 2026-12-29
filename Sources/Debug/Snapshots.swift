#if DEBUG
    import SwiftUI

    /// `FreeDot --snapshots <folder>` renders every view to a PNG with sample data.
    enum Snapshots {
        private static var windows: [(String, NSWindow)] = []

        static func run(to folder: String) {
            cleanUpTestRun()
            Prefs.shared.d.githubUser = "octocat"
            Prefs.shared.d.githubEnabled = true
            Prefs.shared.d.newsEnabled = true
            Prefs.shared.d.weatherEnabled = true
            Prefs.shared.d.place = Place(name: "Paris, France", latitude: 48.85, longitude: 2.35)
            NotesService.shared.text = "Sample note\n- one\n- two"
            let art = NSImage(size: NSSize(width: 200, height: 200), flipped: false) { r in
                NSGradient(colors: [.systemOrange, .systemPink, .systemPurple])!.draw(in: r, angle: 60)
                return true
            }
            let media = MediaService.shared
            media.track = Track(
                title: "Sample Song", artist: "Sample Artist", album: "Sample Album", duration: 214,
                elapsed: 83, playing: true)
            media.artwork = art
            media.artColor = Color(hue: 0.94, saturation: 0.55, brightness: 1)
            for f in [
                "/System/Library/CoreServices/SystemVersion.plist", "/System/Applications/Calculator.app",
            ] { ShelfService.shared.add(URL(fileURLWithPath: f)) }

            let notch = CGSize(width: 185, height: 32)
            func add(_ name: String, _ size: CGSize, _ view: some View) {
                let w = NSWindow(
                    contentRect: NSRect(x: -5000, y: -5000, width: size.width, height: size.height),
                    styleMask: [.borderless], backing: .buffered, defer: false)
                w.contentView = NSHostingView(rootView: view)
                w.backgroundColor = .init(red: 0.35, green: 0.45, blue: 0.6, alpha: 1)
                w.orderFrontRegardless()
                windows.append((name, w))
            }
            for tab in TabID.allCases {
                let s = NotchState(notch: notch, isReal: true, maxWidth: 1400)
                s.tab = tab
                s.isOpen = true
                add("tab-\(tab.rawValue)", CGSize(width: 800, height: 256), NotchView(state: s))
            }
            // Dot in a few situations, frozen at different moments
            let scenes: [(String, DotState.Mood, DotService.Reaction?, String)] = [
                ("walk-1", .happy, nil, ""), ("walk-2", .happy, nil, ""),
                ("play", .happy, .playing, "Again, again!"),
                ("eat", .hungry, .eating, "Yum!"), ("nap", .sleeping, nil, ""),
                ("bored", .bored, nil, "Wanna play?"),
            ]
            for (i, scene) in scenes.enumerated() {
                let view = Canvas { canvas, size in
                    canvas.translateBy(x: size.width / 2, y: size.height - 18)
                    DotSprite(
                        mood: scene.1, reaction: scene.2, dancing: false, charging: false, walking: i < 2,
                        direction: i == 0 ? 1 : -1, frame: i == 0 ? 2 : 5
                    ).draw(&canvas, pixel: 6)
                }
                add("dot-\(scene.0)", CGSize(width: 220, height: 130), view.background(.black))
            }
            add(
                "closed", CGSize(width: 460, height: 60),
                NotchView(state: NotchState(notch: notch, isReal: true, maxWidth: 1400)))
            add("settings-live", CGSize(width: 480, height: 560), LivePage().formStyle(.grouped))
            add("settings-tabs", CGSize(width: 480, height: 480), TabsPage())
            add("settings-github", CGSize(width: 480, height: 560), GitHubPage().formStyle(.grouped))

            add("welcome", CGSize(width: 520, height: 700), WelcomeView {})
            add("settings-look", CGSize(width: 480, height: 560), LookPage().formStyle(.grouped))
            add("settings", CGSize(width: 660, height: 480), SettingsView())

            DispatchQueue.main.asyncAfter(deadline: .now() + 7) {
                save(folder)
                ActivityCenter.shared.show(
                    Activity(id: "volume", icon: "speaker.wave.2.fill", kind: .level(0.6), duration: 5))
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    save(folder, only: "closed", as: "closed-hud")
                    TimerService.shared.start(seconds: 1500, mode: .work)
                    Prefs.shared.d.background = .tinted
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                        save(folder, only: "tab-timer", as: "timer-running")
                        save(folder, only: "tab-media", as: "media-tinted")
                        print(
                            "cpu samples", StatsService.shared.cpu.count, "news errors",
                            NewsService.shared.errors, "github errors", GitHubService.shared.errors)
                        cleanUpTestRun()
                        exit(0)
                    }
                }
            }
        }

        private static func save(_ folder: String, only: String? = nil, as rename: String? = nil) {
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            for (name, w) in windows where only == nil || only == name {
                guard let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else {
                    continue
                }
                v.cacheDisplay(in: v.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(
                    to: URL(fileURLWithPath: "\(folder)/\(rename ?? name).png"))
            }
        }
    }
#endif
