import SwiftUI

enum WelcomeWindow {
    private static var window: NSWindow?
    static func show() {
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 700), styleMask: [.titled, .closable],
            backing: .buffered, defer: false)
        w.title = "Welcome to FreeDot"
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(
            rootView: WelcomeView { [weak w] in
                Prefs.shared.d.welcomed = true
                w?.close()
            })
        w.center()
        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }
}

struct WelcomeView: View {
    let done: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                DotImage().frame(width: 104, height: 104)
                Text("Welcome to FreeDot").font(.title.bold())
                Text(
                    "Hover over the notch to open it. Everything below is off until you turn it on, and you can change it later in Settings."
                )
                .foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(
                    horizontal: false, vertical: true)
            }.padding([.top, .horizontal], 20)
            Form {
                PrivacyChoices()
                WeatherSection(showToggle: false)
            }.formStyle(.grouped)
            Button("Done", action: done).keyboardShortcut(.defaultAction).controlSize(.large).padding(
                .bottom, 18)
        }.frame(width: 520, height: 700)
    }
}

/// Dot, the little computer that lives in FreeDot.
struct DotImage: View {
    static let image = Bundle.main.url(forResource: "Dot", withExtension: "png").flatMap(
        NSImage.init(contentsOf:))
    var body: some View {
        if let image = Self.image {
            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                .accessibilityLabel("Dot")
        }
    }
}

/// The opt-in switches, shown on first launch and in Settings > Privacy.
struct PrivacyChoices: View {
    @ObservedObject private var prefs = Prefs.shared
    var body: some View {
        Section("Uses the internet") {
            choice("News", "Contacts the sites you choose, such as Hacker News.", $prefs.d.newsEnabled)
            choice("GitHub", "Contacts github.com with the username you enter.", $prefs.d.githubEnabled)
            choice("Weather", "Sends the city you pick to open-meteo.com.", $prefs.d.weatherEnabled)
        }
        Section("Stays on this Mac") {
            choice(
                "Clipboard history",
                "Remembers your last 30 copies until you quit. Skips passwords that are marked private.",
                $prefs.d.clipboardEnabled
            )
            .onChange(of: prefs.d.clipboardEnabled) { _, _ in ClipboardService.shared.refresh() }
        }
    }
    private func choice(_ title: String, _ detail: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            Text(title)
            Text(detail)
        }
    }
}

struct PrivacyFacts: View {
    var body: some View {
        Section("Good to know") {
            Text(
                "FreeDot has no accounts, analytics or ads. Calendar, reminders, camera and Accessibility are used only after you allow each one in macOS."
            )
            Text(
                "Your GitHub token is in the keychain. Notes are a text file on this Mac. Shelf items are remembered by their location; the files themselves are not copied."
            )
            Button("Show FreeDot's files in Finder") {
                try? makePrivateFolder(appFolder)
                NSWorkspace.shared.open(appFolder)
            }
        }.font(.callout)
    }
}

struct WeatherSection: View {
    var showToggle = true
    @ObservedObject private var prefs = Prefs.shared
    @State private var query = ""
    @State private var results: [Place] = []
    @State private var message = ""
    var body: some View {
        if showToggle || prefs.d.weatherEnabled {
            Section("Weather") {
                if showToggle { Toggle("Use Weather", isOn: $prefs.d.weatherEnabled) }
                if let p = prefs.d.place { LabeledContent("City", value: p.name) }
                HStack {
                    TextField("Find a city", text: $query, prompt: Text("Paris")).onSubmit(search)
                    Button("Search", action: search).disabled(
                        query.trimmingCharacters(in: .whitespaces).count < 2 || !prefs.d.weatherEnabled)
                }
                ForEach(results, id: \.self) { r in
                    HStack {
                        Text(r.name).lineLimit(1)
                        Spacer()
                        Button("Choose") {
                            prefs.d.place = r
                            results = []
                            query = ""
                        }
                    }
                }
                if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
                Picker("Units", selection: $prefs.d.fahrenheit) {
                    Text("°C, km/h").tag(false)
                    Text("°F, mph").tag(true)
                }
            }
        }
    }
    private func search() {
        let name = query.trimmingCharacters(in: .whitespaces)
        guard name.count >= 2, prefs.d.weatherEnabled else { return }
        message = "Searching…"
        Task { @MainActor in
            do {
                results = try await WeatherService.search(name)
                message = results.isEmpty ? "No city found with that name" : ""
            } catch {
                results = []
                message = "Couldn't search: \(error.localizedDescription)"
            }
        }
    }
}
