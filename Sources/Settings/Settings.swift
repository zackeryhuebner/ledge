import SwiftUI
import ServiceManagement

enum SettingsPage: String, CaseIterable, Identifiable {
    case general = "General", tabs = "Tabs", look = "Appearance", live = "Live Activities", github = "GitHub",
        news = "News", weather = "Weather", privacy = "Privacy"
    var id: String { rawValue }
    var icon: String {
        [
            "General": "gearshape", "Tabs": "square.grid.2x2", "Appearance": "paintbrush",
            "Live Activities": "waveform", "GitHub": "chevron.left.forwardslash.chevron.right",
            "News": "newspaper", "Weather": "cloud.sun", "Privacy": "hand.raised",
        ][rawValue]!
    }
}

final class SettingsNav: ObservableObject {
    static let shared = SettingsNav()
    @Published var page: SettingsPage? = .general
}

enum SettingsWindow {
    private static var window: NSWindow?
    static func show(_ page: SettingsPage? = nil) {
        if let page { SettingsNav.shared.page = page }
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 660, height: 480),
                styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            w.title = "FreeDot Settings"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsView())
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @ObservedObject private var nav = SettingsNav.shared
    var body: some View {
        NavigationSplitView {
            List(SettingsPage.allCases, selection: $nav.page) { p in
                Label(p.rawValue, systemImage: p.icon).tag(p)
            }.navigationSplitViewColumnWidth(180)
                .safeAreaInset(edge: .bottom) { DotImage().frame(width: 92, height: 92).padding(.bottom, 14) }
        } detail: {
            Group {
                switch nav.page ?? .general {
                case .general: GeneralPage()
                case .tabs: TabsPage()
                case .look: LookPage()
                case .live: LivePage()
                case .github: GitHubPage()
                case .news: NewsPage()
                case .weather: Form { WeatherSection() }
                case .privacy:
                    Form {
                        PrivacyChoices()
                        PrivacyFacts()
                    }
                }
            }.formStyle(.grouped)
        }.frame(width: 660, height: 480)
    }
}

struct GeneralPage: View {
    @ObservedObject private var prefs = Prefs.shared
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    var body: some View {
        Form {
            Section {
                Toggle(
                    "Open at login",
                    isOn: Binding(
                        get: { login },
                        set: { on in
                            do {
                                if on {
                                    try SMAppService.mainApp.register()
                                } else {
                                    try SMAppService.mainApp.unregister()
                                }
                                loginError = nil
                            } catch { loginError = error.localizedDescription }
                            login = SMAppService.mainApp.status == .enabled
                        }))
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
                Toggle("Show on external displays", isOn: $prefs.d.externalDisplays)
                Toggle("Show over full-screen apps", isOn: $prefs.d.showInFullScreen)
            }
            Section("Opening") {
                LabeledContent("Hover delay") {
                    Slider(value: $prefs.d.hoverDelay, in: 0...0.6)
                    Text("\(Int(prefs.d.hoverDelay * 1000)) ms").monospacedDigit().frame(width: 55)
                }
                LabeledContent("Animation speed") {
                    Slider(value: $prefs.d.animationSpeed, in: 0.6...1.8)
                    Text(String(format: "%.1f×", prefs.d.animationSpeed)).monospacedDigit().frame(width: 55)
                }
                Toggle("Trackpad tap when it opens", isOn: $prefs.d.haptics)
            }
            Section("Clipboard") {
                Toggle("Keep clipboard history", isOn: $prefs.d.clipboardEnabled).onChange(
                    of: prefs.d.clipboardEnabled
                ) { _, _ in ClipboardService.shared.refresh() }
                Toggle("Paste right away when I pick a clip", isOn: $prefs.d.clipboardPaste)
                Text("Pasting right away needs Accessibility access. Without it, the clip is copied.").font(
                    .caption
                ).foregroundStyle(.secondary)
            }
            Section("Pomodoro") {
                Stepper("Focus: \(prefs.d.workMinutes) min", value: $prefs.d.workMinutes, in: 5...90, step: 5)
                Stepper("Break: \(prefs.d.breakMinutes) min", value: $prefs.d.breakMinutes, in: 1...30)
            }
        }
    }
}

struct TabsPage: View {
    @ObservedObject private var prefs = Prefs.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Drag to reorder. The first tab shows when the app starts.").font(.callout).foregroundStyle(
                .secondary
            ).padding([.horizontal, .top], 20)
            List {
                ForEach($prefs.d.tabs) { $t in
                    HStack {
                        Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                        Label(t.id.title, systemImage: t.id.icon)
                        Spacer()
                        Toggle(t.id.title, isOn: $t.enabled).labelsHidden().toggleStyle(.switch).controlSize(
                            .small
                        )
                        .disabled(t.enabled && prefs.enabledTabs.count == 1)
                    }.padding(.vertical, 3)
                }.onMove { prefs.d.tabs.move(fromOffsets: $0, toOffset: $1) }
            }
        }
    }
}

struct LookPage: View {
    @ObservedObject private var prefs = Prefs.shared
    var body: some View {
        Form {
            Section {
                Picker("Background", selection: $prefs.d.background) {
                    ForEach(BackgroundStyle.allCases) { Text($0.title).tag($0) }
                }
                Picker("Accent color", selection: $prefs.d.accent) {
                    ForEach(AccentChoice.allCases) {
                        Text($0 == .artwork ? "Match album art" : $0.rawValue.capitalized).tag($0)
                    }
                }
                Toggle("Shadow", isOn: $prefs.d.shadow)
            }
            Section("Size") {
                LabeledContent("Width") {
                    Slider(value: $prefs.d.width, in: 600...860)
                    Text("\(Int(prefs.d.width))").monospacedDigit().frame(width: 40)
                }
                LabeledContent("Height") {
                    Slider(value: $prefs.d.height, in: 200...320)
                    Text("\(Int(prefs.d.height))").monospacedDigit().frame(width: 40)
                }
                LabeledContent("Corner radius") {
                    Slider(value: $prefs.d.cornerRadius, in: 8...44)
                    Text("\(Int(prefs.d.cornerRadius))").monospacedDigit().frame(width: 40)
                }
            }
            Button("Reset appearance") {
                let d = PrefsData()
                prefs.d.background = d.background
                prefs.d.accent = d.accent
                prefs.d.shadow = d.shadow
                prefs.d.width = d.width
                prefs.d.height = d.height
                prefs.d.cornerRadius = d.cornerRadius
            }
        }
    }
}

struct LivePage: View {
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var hud = HUDService.shared
    var body: some View {
        Form {
            Section("Volume and brightness") {
                Toggle("Show in the notch", isOn: $prefs.d.hud).onChange(of: prefs.d.hud) { _, _ in
                    hud.refresh()
                }
                if prefs.d.hud {
                    if hud.intercepting {
                        Label("Replacing the macOS popups", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Text(
                            "Accessibility access lets FreeDot hide the macOS popups and show brightness. It only listens to volume and brightness keys, never typing."
                        ).font(.caption).foregroundStyle(.secondary)
                        Button("Allow Accessibility access…") { hud.requestAccess() }
                    }
                }
            }
            Section("Show in the closed notch") {
                Toggle("Music that's playing", isOn: $prefs.d.mediaActivity)
                Toggle("Running timer", isOn: $prefs.d.timerActivity)
                Toggle("Charging and low battery", isOn: $prefs.d.batteryActivity)
                Toggle("Camera and microphone in use", isOn: $prefs.d.privacyDots)
                Toggle("Bluetooth audio connected", isOn: $prefs.d.audioDeviceActivity)
                Toggle("Mac unlocked", isOn: $prefs.d.unlockActivity)
            }
        }
    }
}

struct GitHubPage: View {
    @ObservedObject private var prefs = Prefs.shared
    @ObservedObject private var gh = GitHubService.shared
    @State private var token = ""
    @State private var message = ""
    var body: some View {
        Form {
            Section {
                Toggle("Use GitHub", isOn: $prefs.d.githubEnabled)
                TextField("Username", text: $prefs.d.githubUser, prompt: Text("octocat")).onChange(
                    of: prefs.d.githubUser
                ) { _, _ in gh.invalidate() }
            }
            Section("Sections") {
                Toggle("Contribution grid and streak", isOn: $prefs.d.ghGrid)
                Toggle("Pull requests and reviews", isOn: $prefs.d.ghPulls)
                Toggle("Notifications (needs token)", isOn: $prefs.d.ghNotifications)
                Toggle("Actions runs (needs token)", isOn: $prefs.d.ghActions)
                Toggle("Top repos today", isOn: $prefs.d.ghTrending)
            }.onChange(of: [
                prefs.d.ghGrid, prefs.d.ghPulls, prefs.d.ghNotifications, prefs.d.ghActions,
                prefs.d.ghTrending,
            ]) { _, _ in gh.invalidate() }
            Section("Access token (optional)") {
                SecureField(
                    "Token", text: $token, prompt: Text(gh.hasToken ? "Saved in your keychain" : "ghp_…"))
                HStack {
                    Button("Save") {
                        message = gh.setToken(token) ? "Saved" : "Couldn't save to the keychain"
                        token = ""
                    }.disabled(token.isEmpty)
                    if gh.hasToken {
                        Button("Remove", role: .destructive) {
                            _ = gh.setToken("")
                            message = "Removed"
                        }
                    }
                    Text(message).foregroundStyle(.secondary)
                    Spacer()
                    Link(
                        "Create one on GitHub",
                        destination: URL(
                            string:
                                "https://github.com/settings/tokens/new?description=FreeDot&scopes=repo,notifications"
                        )!)
                }
                Text(
                    "Adds private repos, CI status, notifications and Actions. Notifications need a classic token with the “notifications” scope; private repos need “repo”."
                ).font(.caption).foregroundStyle(.secondary)
            }
        }.onAppear { gh.loadToken() }
    }
}

struct NewsPage: View {
    @ObservedObject private var prefs = Prefs.shared
    @State private var feed = ""
    @State private var sub = ""
    var body: some View {
        Form {
            Section("Sources") {
                Toggle("Use News", isOn: $prefs.d.newsEnabled)
                Toggle("Hacker News", isOn: $prefs.d.hackerNews)
                Toggle("The Verge", isOn: $prefs.d.verge)
                Toggle("Ars Technica", isOn: $prefs.d.ars)
                Toggle("Lobsters", isOn: $prefs.d.lobsters)
            }
            Section("Your RSS feeds") {
                editable($prefs.d.customFeeds)
                HStack {
                    TextField("Feed URL", text: $feed, prompt: Text("https://example.com/feed.xml")).onSubmit(
                        addFeed)
                    Button("Add", action: addFeed).disabled(!validFeed)
                }
            }
            Section("Subreddit shortcuts") {
                editable($prefs.d.subreddits)
                HStack {
                    TextField("Subreddit", text: $sub, prompt: Text("programming")).onSubmit(addSub)
                    Button("Add", action: addSub).disabled(cleanSub.isEmpty)
                }
                Text(
                    "These open in your browser. Reddit shut down its feeds in November 2026, so posts can't be shown here."
                ).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private func editable(_ list: Binding<[String]>) -> some View {
        ForEach(list.wrappedValue, id: \.self) { item in
            HStack {
                Text(item).lineLimit(1)
                Spacer()
                Button {
                    list.wrappedValue.removeAll { $0 == item }
                } label: {
                    Image(systemName: "minus.circle")
                }.buttonStyle(.borderless).accessibilityLabel("Remove \(item)")
            }
        }
    }
    private var cleanFeed: String { feed.trimmingCharacters(in: .whitespaces) }
    private var validFeed: Bool { cleanFeed.hasPrefix("https://") && URL(string: cleanFeed)?.host() != nil }
    private func addFeed() {
        guard validFeed, !prefs.d.customFeeds.contains(cleanFeed) else { return }
        prefs.d.customFeeds.append(cleanFeed)
        feed = ""
    }
    private var cleanSub: String {
        sub.replacingOccurrences(of: "r/", with: "").filter {
            $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_")
        }
    }
    private func addSub() {
        guard !cleanSub.isEmpty, !prefs.d.subreddits.contains(cleanSub) else { return }
        prefs.d.subreddits.append(cleanSub)
        sub = ""
    }
}
