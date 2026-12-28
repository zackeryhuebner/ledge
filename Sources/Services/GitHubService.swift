import SwiftUI

struct PullItem: Identifiable, Equatable {
    enum Checks { case passing, failing, running, unknown }
    var id: String { url }
    var title: String, repo: String, number: Int, url: String
    var needsReview: Bool, draft: Bool
    var checks = Checks.unknown
}
struct GHRow: Identifiable, Equatable {
    var id: String
    var icon: String
    var tint: Color
    var title: String
    var detail: String
    var url: String
}

@MainActor final class GitHubService: ObservableObject {
    static let shared = GitHubService()
    @Published private(set) var grid: [GridDay] = []
    @Published private(set) var pulls: [PullItem] = []
    @Published private(set) var notifications: [GHRow] = []
    @Published private(set) var runs: [GHRow] = []
    @Published private(set) var trending: [TrendingRepo] = []
    @Published private(set) var errors: [String: String] = [:]
    @Published private(set) var loading = false
    @Published private(set) var hasToken = false
    private var token: String?
    private var tokenLoaded = false
    private var loadedAt = Date.distantPast
    private var reloadAgain = false

    func setToken(_ value: String) -> Bool {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let ok = Keychain.write(clean)
        token = ok && !clean.isEmpty ? clean : nil
        tokenLoaded = true
        hasToken = token != nil
        invalidate()
        return ok
    }
    func invalidate() { loadedAt = .distantPast }
    func loadToken() {
        guard !tokenLoaded else { return }
        tokenLoaded = true
        token = Keychain.read()
        hasToken = token != nil
    }

    func refresh(force: Bool = false) {
        guard Prefs.shared.d.githubEnabled, force || Date().timeIntervalSince(loadedAt) > 300 else { return }
        if loading {
            reloadAgain = force
            return
        }
        loading = true
        loadedAt = Date()
        loadToken()
        Task {
            let p = Prefs.shared.d
            let user =
                p.githubUser.trimmingCharacters(in: .whitespaces).addingPercentEncoding(
                    withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-"))) ?? ""
            errors = [:]
            await withTaskGroup(of: Void.self) { g in
                if p.ghTrending {
                    g.addTask {
                        await self.load("trending") {
                            self.trending = try await Web.page("https://github.com/trending?since=daily") {
                                Parse.trending($0)
                            }
                        }
                    }
                }
                if p.ghGrid, !user.isEmpty {
                    g.addTask {
                        await self.load("grid") {
                            self.grid = try await Web.page("https://github.com/users/\(user)/contributions") {
                                Parse.contributions($0)
                            }
                        }
                    }
                }
                if p.ghPulls, !user.isEmpty {
                    g.addTask { await self.load("pulls") { try await self.loadPulls(user) } }
                }
                if self.token != nil {
                    if p.ghNotifications {
                        g.addTask { await self.load("notifications") { try await self.loadNotifications() } }
                    }
                    if p.ghActions { g.addTask { await self.load("actions") { try await self.loadRuns() } } }
                }
            }
            loading = false
            if reloadAgain {
                reloadAgain = false
                refresh(force: true)
            }
        }
    }

    private func load(_ name: String, _ work: @MainActor () async throws -> Void) async {
        do { try await work() } catch { errors[name] = error.localizedDescription }
    }

    private func api(_ path: String) async throws -> Any {
        var h = ["Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28"]
        if let token { h["Authorization"] = "Bearer \(token)" }
        return try JSONSerialization.jsonObject(
            with: try await Web.get("https://api.github.com" + path, headers: h))
    }

    private func loadPulls(_ user: String) async throws {
        var found: [PullItem] = []
        for (query, review) in [("review-requested:\(user)", true), ("author:\(user)", false)] {
            let result =
                try await api(
                    "/search/issues?per_page=10&sort=updated&q=is:pr+is:open+archived:false+\(query)")
                as? [String: Any]
            for i in result?["items"] as? [[String: Any]] ?? [] {
                guard let url = i["html_url"] as? String, let number = i["number"] as? Int else { continue }
                let repo = (i["repository_url"] as? String ?? "").replacingOccurrences(
                    of: "https://api.github.com/repos/", with: "")
                found.append(
                    PullItem(
                        title: i["title"] as? String ?? "", repo: repo, number: number, url: url,
                        needsReview: review, draft: i["draft"] as? Bool ?? false))
            }
        }
        pulls = found
        // CI status costs two calls per PR, so only with a token (60 an hour without).
        guard token != nil else { return }
        for pr in found.prefix(6) {
            guard let detail = try? await api("/repos/\(pr.repo)/pulls/\(pr.number)") as? [String: Any],
                let sha = (detail["head"] as? [String: Any])?["sha"] as? String,
                let checks = try? await api("/repos/\(pr.repo)/commits/\(sha)/check-runs?per_page=50")
                    as? [String: Any],
                let list = checks["check_runs"] as? [[String: Any]], !list.isEmpty,
                let index = pulls.firstIndex(where: { $0.id == pr.id })
            else { continue }
            let bad = ["failure", "timed_out", "cancelled", "action_required"]
            pulls[index].checks =
                list.contains { bad.contains($0["conclusion"] as? String ?? "") }
                ? .failing
                : list.contains { $0["status"] as? String != "completed" } ? .running : .passing
        }
    }

    private func loadNotifications() async throws {
        let list = try await api("/notifications?per_page=15") as? [[String: Any]] ?? []
        notifications = list.compactMap { n in
            guard let id = n["id"] as? String, let subject = n["subject"] as? [String: Any],
                let repo = n["repository"] as? [String: Any]
            else { return nil }
            let type = subject["type"] as? String ?? ""
            let web = (subject["url"] as? String)?.replacingOccurrences(
                of: "api.github.com/repos", with: "github.com"
            ).replacingOccurrences(of: "/pulls/", with: "/pull/").replacingOccurrences(
                of: "/commits/", with: "/commit/")
            return GHRow(
                id: id,
                icon: type == "PullRequest"
                    ? "arrow.triangle.pull" : type == "Issue" ? "smallcircle.filled.circle" : "bell.fill",
                tint: .blue,
                title: subject["title"] as? String ?? "", detail: repo["full_name"] as? String ?? "",
                url: type == "Release"
                    ? "https://github.com/notifications" : web ?? "https://github.com/notifications")
        }
    }

    private func loadRuns() async throws {
        let repos = try await api("/user/repos?sort=pushed&per_page=5") as? [[String: Any]] ?? []
        var rows: [(String, GHRow)] = []
        for repo in repos {
            guard let name = repo["full_name"] as? String,
                let r = try? await api("/repos/\(name)/actions/runs?per_page=3") as? [String: Any]
            else { continue }
            for run in r["workflow_runs"] as? [[String: Any]] ?? [] {
                guard let id = run["id"] as? Int, let url = run["html_url"] as? String else { continue }
                let done = run["status"] as? String == "completed",
                    ok = run["conclusion"] as? String == "success"
                rows.append(
                    (
                        run["created_at"] as? String ?? "",
                        GHRow(
                            id: "\(id)",
                            icon: !done ? "clock.fill" : ok ? "checkmark.circle.fill" : "xmark.circle.fill",
                            tint: !done ? .yellow : ok ? .green : .red,
                            title: run["display_title"] as? String ?? run["name"] as? String ?? "Workflow",
                            detail: "\(name) · \(run["name"] as? String ?? "")", url: url)
                    ))
            }
        }
        runs = rows.sorted { $0.0 > $1.0 }.prefix(10).map(\.1)
    }
}
