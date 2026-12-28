import SwiftUI

struct Headline: Identifiable, Equatable {
    var id: String { link }
    var title: String, link: String, source: String, detail: String
    var date: Date?
}

@MainActor final class NewsService: ObservableObject {
    static let shared = NewsService()
    @Published private(set) var bySource: [String: [Headline]] = [:]
    @Published private(set) var errors: [String: String] = [:]
    @Published private(set) var loading = false
    private var fetched: [String: Date] = [:]

    var sources: [String] {
        let p = Prefs.shared.d
        return (p.hackerNews ? ["Hacker News"] : []) + (p.verge ? ["The Verge"] : [])
            + (p.ars ? ["Ars Technica"] : []) + (p.lobsters ? ["Lobsters"] : []) + p.customFeeds
    }

    func refresh(force: Bool = false) {
        guard Prefs.shared.d.newsEnabled, !loading else { return }
        let wanted = sources
        let stale = wanted.filter { force || Date().timeIntervalSince(fetched[$0] ?? .distantPast) > 900 }
        guard !stale.isEmpty else { return }
        loading = true
        Task {
            await withTaskGroup(of: Void.self) { g in for s in stale { g.addTask { await self.load(s) } } }
            loading = false
        }
    }

    /// Custom feeds are identified by their URL; show just the site name.
    static func name(_ source: String) -> String {
        guard source.hasPrefix("http"), let host = URL(string: source)?.host() else { return source }
        return host.replacingOccurrences(of: "www.", with: "")
    }

    private func load(_ source: String) async {
        do {
            let items: [Headline]
            switch source {
            case "Hacker News":
                let o =
                    try JSONSerialization.jsonObject(
                        with: try await Web.get(
                            "https://hn.algolia.com/api/v1/search?tags=front_page&hitsPerPage=20"))
                    as? [String: Any]
                items = (o?["hits"] as? [[String: Any]] ?? []).compactMap { h in
                    guard let title = h["title"] as? String, let id = h["objectID"] as? String else {
                        return nil
                    }
                    let link =
                        (h["url"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                        ?? "https://news.ycombinator.com/item?id=\(id)"
                    return Headline(
                        title: title, link: link, source: source,
                        detail:
                            "\(h["points"] as? Int ?? 0) points · \(h["num_comments"] as? Int ?? 0) comments",
                        date: (h["created_at_i"] as? Double).map { Date(timeIntervalSince1970: $0) })
                }
            case "The Verge": items = try await feed("https://www.theverge.com/rss/index.xml", source)
            case "Ars Technica":
                items = try await feed("https://feeds.arstechnica.com/arstechnica/index", source)
            case "Lobsters": items = try await feed("https://lobste.rs/rss", source)
            default: items = try await feed(source, Self.name(source))
            }
            bySource[source] = items
            errors[source] = nil
            fetched[source] = Date()
        } catch {
            errors[source] = error.localizedDescription
        }
    }

    private func feed(_ url: String, _ source: String) async throws -> [Headline] {
        Parse.feed(try await Web.get(url)).prefix(20).map {
            Headline(title: $0.title, link: $0.link, source: source, detail: "", date: $0.date)
        }
    }
}
