import SwiftUI

struct GitHubTab: View {
    @ObservedObject private var gh = GitHubService.shared
    @ObservedObject private var prefs = Prefs.shared
    @State private var picked: String?

    private var sections: [String] {
        let p = prefs.d
        return (p.ghGrid ? ["Activity"] : []) + (p.ghPulls ? ["PRs"] : [])
            + (p.ghNotifications ? ["Inbox"] : []) + (p.ghActions ? ["Actions"] : [])
            + (p.ghTrending ? ["Trending"] : [])
    }
    private var section: String {
        picked.flatMap { sections.contains($0) ? $0 : nil } ?? sections.first ?? ""
    }

    var body: some View {
        if !prefs.d.githubEnabled {
            TurnOn(
                icon: "chevron.left.forwardslash.chevron.right", title: "GitHub is off",
                detail: "Turning it on contacts github.com when you open this tab."
            ) { prefs.d.githubEnabled = true }
        } else {
            VStack(spacing: 8) {
                Chips(
                    items: sections, selected: section, loading: gh.loading, pick: { picked = $0 },
                    refresh: { gh.refresh(force: true) })
                content.frame(maxHeight: .infinity)
            }.onAppear { gh.refresh() }
        }
    }

    @ViewBuilder private var content: some View {
        switch section {
        case "Trending":
            list(gh.trending, "trending", "No trending repos") { r in
                LinkRow(
                    icon: "star.fill", tint: .yellow, title: r.name, detail: r.summary,
                    trailing: r.today.isEmpty ? r.stars : "+\(r.today) today",
                    url: "https://github.com/\(r.name)")
            }
        case "Activity": if needsUser { userPrompt } else { grid }
        case "PRs":
            if needsUser {
                userPrompt
            } else {
                list(gh.pulls, "pulls", "No open pull requests") { p in
                    LinkRow(
                        icon: icon(p.checks), tint: tint(p.checks), title: p.title,
                        detail: "\(p.repo) #\(p.number)" + (p.draft ? " · Draft" : ""),
                        trailing: p.needsReview ? "Review" : "", url: p.url)
                }
            }
        case "Inbox":
            if !gh.hasToken {
                tokenPrompt
            } else {
                list(gh.notifications, "notifications", "Inbox zero") {
                    LinkRow(
                        icon: $0.icon, tint: $0.tint, title: $0.title, detail: $0.detail, trailing: "",
                        url: $0.url)
                }
            }
        case "Actions":
            if !gh.hasToken {
                tokenPrompt
            } else {
                list(gh.runs, "actions", "No recent runs") {
                    LinkRow(
                        icon: $0.icon, tint: $0.tint, title: $0.title, detail: $0.detail, trailing: "",
                        url: $0.url)
                }
            }
        default:
            EmptyState(icon: "square.grid.3x3", title: "Every section is off", button: "Settings") {
                SettingsWindow.show(.github)
            }
        }
    }
    private var needsUser: Bool { prefs.d.githubUser.trimmingCharacters(in: .whitespaces).isEmpty }
    private var userPrompt: some View {
        EmptyState(icon: "person.crop.circle", title: "Add your GitHub username", button: "Open Settings") {
            SettingsWindow.show(.github)
        }
    }
    private var tokenPrompt: some View {
        EmptyState(icon: "key.fill", title: "This needs a GitHub token", button: "Open Settings") {
            SettingsWindow.show(.github)
        }
    }

    private func icon(_ c: PullItem.Checks) -> String {
        switch c {
        case .passing: return "checkmark.circle.fill"
        case .failing: return "xmark.circle.fill"
        case .running: return "clock.fill"
        case .unknown: return "arrow.triangle.pull"
        }
    }
    private func tint(_ c: PullItem.Checks) -> Color {
        switch c {
        case .passing: return .green
        case .failing: return .red
        case .running: return .yellow
        case .unknown: return .white.opacity(0.7)
        }
    }

    @ViewBuilder private func list<T: Identifiable, R: View>(
        _ items: [T], _ key: String, _ empty: String, @ViewBuilder row: @escaping (T) -> R
    ) -> some View {
        if items.isEmpty {
            if let e = gh.errors[key] {
                EmptyState(icon: "exclamationmark.triangle", title: "Couldn't load", detail: e)
            } else if gh.loading {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyState(icon: "checkmark.circle", title: empty)
            }
        } else {
            ScrollView(showsIndicators: false) { LazyVStack(spacing: 3) { ForEach(items) { row($0) } } }
        }
    }

    private static let greens = [
        Color.white.opacity(0.09), Color(red: 0.05, green: 0.36, blue: 0.2),
        Color(red: 0, green: 0.52, blue: 0.25), Color(red: 0.15, green: 0.72, blue: 0.32),
        Color(red: 0.34, green: 0.93, blue: 0.45),
    ]
    @ViewBuilder private var grid: some View {
        if gh.grid.isEmpty {
            list(gh.trending.prefix(0).map { $0 }, "grid", "No activity found") { _ in EmptyView() }
        } else {
            let days = gh.grid, weeks = Int(ceil(Double(days.count) / 7))
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 14) {
                    Text("\(days.reduce(0) { $0 + $1.count }.formatted()) contributions this year").font(
                        .system(size: 12, weight: .semibold))
                    Label("\(Parse.streak(days)) day streak", systemImage: "flame.fill").font(
                        .system(size: 11, weight: .medium)
                    ).foregroundStyle(.orange)
                    Spacer()
                    if let last = days.last {
                        Text("\(last.count) today").font(.system(size: 11)).foregroundStyle(
                            .white.opacity(0.6))
                    }
                }
                Canvas { ctx, size in
                    let cell = min(size.width / CGFloat(weeks), size.height / 7), gap = cell * 0.2
                    let x0 = (size.width - cell * CGFloat(weeks)) / 2
                    for (i, d) in days.enumerated() {
                        let r = CGRect(
                            x: x0 + CGFloat(i / 7) * cell, y: CGFloat(i % 7) * cell, width: cell - gap,
                            height: cell - gap)
                        ctx.fill(
                            Path(roundedRect: r, cornerRadius: cell * 0.2),
                            with: .color(Self.greens[min(4, max(0, d.level))]))
                    }
                }.accessibilityLabel("Contribution grid")
                    .onTapGesture { openLink("https://github.com/\(prefs.d.githubUser)") }
            }
        }
    }
}
