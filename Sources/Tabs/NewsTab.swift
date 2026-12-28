import SwiftUI

struct NewsTab: View {
    let accent: Color
    @ObservedObject private var news = NewsService.shared
    @ObservedObject private var prefs = Prefs.shared
    @State private var picked = "All"
    var body: some View {
        if prefs.d.newsEnabled {
            headlines
        } else {
            TurnOn(
                icon: "newspaper.fill", title: "News is off",
                detail: "Turning it on contacts the sources you choose in Settings when you open this tab."
            ) { prefs.d.newsEnabled = true }
        }
    }
    @ViewBuilder private var headlines: some View {
        let sources = news.sources, current = sources.contains(picked) ? picked : "All"
        let items = current == "All" ? mixed(sources) : news.bySource[current] ?? []
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Chips(
                    items: ["All"] + sources, selected: current, loading: news.loading,
                    label: NewsService.name, pick: { picked = $0 }, refresh: { news.refresh(force: true) })
                if !prefs.d.subreddits.isEmpty {
                    Menu("Reddit") {
                        ForEach(prefs.d.subreddits, id: \.self) { s in
                            Button("r/\(s)") { openLink("https://www.reddit.com/r/\(s)/top/?t=day") }
                        }
                    }
                    .menuStyle(.borderlessButton).tint(.white).fixedSize().font(
                        .system(size: 11, weight: .semibold)
                    ).help("Open a subreddit in your browser")
                }
            }
            if items.isEmpty {
                if news.loading {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    EmptyState(
                        icon: "newspaper",
                        title: sources.isEmpty ? "No sources turned on" : "Couldn't load headlines",
                        detail: sources.compactMap { news.errors[$0] }.first ?? "")
                }
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 3) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, h in
                            LinkRow(
                                icon: "circle.fill", tint: accent.opacity(0.7), title: h.title,
                                detail: [h.source, h.detail].filter { !$0.isEmpty }.joined(separator: " · "),
                                trailing: h.date?.formatted(
                                    .relative(presentation: .numeric, unitsStyle: .narrow)) ?? "", url: h.link
                            )
                        }
                    }
                }
            }
        }.onAppear { news.refresh() }
    }
    /// Takes turns between sources so one busy site does not fill the list.
    private func mixed(_ sources: [String]) -> [Headline] {
        let lists = sources.map { news.bySource[$0] ?? [] }
        return (0..<(lists.map(\.count).max() ?? 0)).flatMap { i in
            lists.compactMap { i < $0.count ? $0[i] : nil }
        }
    }
}
