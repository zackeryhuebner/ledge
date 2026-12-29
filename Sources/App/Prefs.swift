import SwiftUI
import Security

enum TabID: String, Codable, CaseIterable, Identifiable {
    case media, shelf, calendar, clipboard, timer, stats, github, news, mirror, weather, notes, dot
    var id: String { rawValue }
    var title: String {
        switch self {
        case .media: return "Now Playing"
        case .shelf: return "Shelf"
        case .calendar: return "Calendar"
        case .clipboard: return "Clipboard"
        case .timer: return "Timer"
        case .stats: return "System"
        case .github: return "GitHub"
        case .news: return "News"
        case .mirror: return "Mirror"
        case .weather: return "Weather"
        case .notes: return "Notes"
        case .dot: return "Dot"
        }
    }
    var icon: String {
        switch self {
        case .media: return "music.note"
        case .shelf: return "tray.full.fill"
        case .calendar: return "calendar"
        case .clipboard: return "doc.on.clipboard"
        case .timer: return "timer"
        case .stats: return "cpu"
        case .github: return "chevron.left.forwardslash.chevron.right"
        case .news: return "newspaper.fill"
        case .mirror: return "web.camera"
        case .weather: return "cloud.sun.fill"
        case .notes: return "book.closed.fill"
        case .dot: return "face.smiling.inverse"
        }
    }
}

struct TabConfig: Codable, Equatable, Identifiable {
    var id: TabID
    var enabled: Bool
}

enum BackgroundStyle: String, Codable, CaseIterable, Identifiable {
    case black, glass, tinted
    var id: String { rawValue }
    var title: String { ["black": "Black", "glass": "Frosted glass", "tinted": "Tinted"][rawValue]! }
}

enum AccentChoice: String, Codable, CaseIterable, Identifiable {
    case artwork, white, blue, purple, pink, red, orange, yellow, green, teal
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .artwork, .white: return .white
        case .blue: return .blue
        case .purple: return .purple
        case .pink: return .pink
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .teal: return .teal
        }
    }
}

struct PrefsData: Codable, Equatable {
    var tabs = TabID.allCases.map { TabConfig(id: $0, enabled: true) }
    var welcomed = false
    // Nothing goes online until its switch is on. See Web.get for the only network call.
    var newsEnabled = false
    var githubEnabled = false
    var weatherEnabled = false
    // Behaviour
    var hoverDelay = 0.08
    var haptics = true
    var externalDisplays = true
    var showInFullScreen = false
    var animationSpeed = 1.0
    // Appearance
    var background = BackgroundStyle.black
    var accent = AccentChoice.artwork
    var width = 720.0
    var height = 216.0
    var cornerRadius = 26.0
    var shadow = true
    // Live activities
    var mediaActivity = true
    var timerActivity = true
    var hud = true
    var batteryActivity = true
    var privacyDots = true
    var audioDeviceActivity = true
    var unlockActivity = true
    // Clipboard
    var clipboardEnabled = false
    var clipboardPaste = true
    // Timer
    var workMinutes = 25
    var breakMinutes = 5
    // GitHub
    var githubUser = ""
    var ghGrid = true
    var ghPulls = true
    var ghNotifications = false
    var ghActions = false
    var ghTrending = true
    // Weather
    var place: Place?
    var fahrenheit = Locale.current.measurementSystem == .us
    // News
    var hackerNews = true
    var verge = true
    var ars = true
    var lobsters = false
    var customFeeds: [String] = []
    /// Shortcuts that open in the browser. Reddit ended RSS and free API access in November 2026.
    var subreddits = ["programming", "apple"]
}

final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let key = "prefs"
    @Published var d: PrefsData { didSet { if d != oldValue { save() } } }

    private init() {
        d = PrefsData()
        // Lay saved values over the defaults, so a setting added later keeps its default.
        guard let saved = UserDefaults.app.data(forKey: key),
            let savedObject = try? JSONSerialization.jsonObject(with: saved) as? [String: Any],
            let base = try? JSONEncoder().encode(PrefsData()),
            var merged = try? JSONSerialization.jsonObject(with: base) as? [String: Any]
        else { return }
        merged.merge(savedObject) { _, new in new }
        guard let data = try? JSONSerialization.data(withJSONObject: merged),
            var decoded = try? JSONDecoder().decode(PrefsData.self, from: data)
        else { return }
        for tab in TabID.allCases where !decoded.tabs.contains(where: { $0.id == tab }) {
            decoded.tabs.append(TabConfig(id: tab, enabled: true))
        }
        d = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(d) { UserDefaults.app.set(data, forKey: key) }
    }

    var enabledTabs: [TabID] { d.tabs.filter(\.enabled).map(\.id) }
}

/// The GitHub token lives in the login keychain, never in preferences.
enum Keychain {
    private static let base: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "app.freedot.notch",
        kSecAttrAccount as String: "github-token",
    ]
    static func read() -> String? {
        var query = base
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }
    @discardableResult static func write(_ value: String) -> Bool {
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return true }
        var item = base
        item[kSecValueData as String] = Data(value.utf8)
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}

/// True while `--snapshots` or `--self-test` runs, which must never touch real settings or notes.
let isTestRun: Bool = {
    #if DEBUG
        return !Set(CommandLine.arguments).isDisjoint(with: ["--snapshots", "--self-test"])
    #else
        return false
    #endif
}()

/// Separate per run, so test runs can overlap.
let testStore = "app.freedot.test-\(ProcessInfo.processInfo.processIdentifier)"

/// Removes everything a test run wrote.
func cleanUpTestRun() {
    guard isTestRun else { return }
    UserDefaults.app.removePersistentDomain(forName: testStore)
    try? FileManager.default.removeItem(at: appFolder)
}

/// Where the app keeps its own files: notes, and images dropped from web pages.
let appFolder: URL =
    (isTestRun
    ? FileManager.default.temporaryDirectory
    : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])
    .appendingPathComponent(isTestRun ? testStore : "FreeDot", isDirectory: true)

/// Only your account can look inside, whatever the default permissions are.
func makePrivateFolder(_ url: URL) throws {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    for folder in [appFolder, url] {
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    }
}

extension UserDefaults {
    static let app: UserDefaults = {
        #if DEBUG
            if isTestRun { return UserDefaults(suiteName: testStore)! }
        #endif
        return .standard
    }()
}
