import SwiftUI

/// Keeps the GitHub token from following a redirect to some other site.
final class RedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(Self.safe(request, from: task.originalRequest?.url))
    }
    static func safe(_ request: URLRequest, from original: URL?) -> URLRequest? {
        guard request.url?.scheme == "https" else { return nil }
        guard request.url?.host() != original?.host() else { return request }
        var clean = request
        clean.setValue(nil, forHTTPHeaderField: "Authorization")
        return clean
    }
}

enum Web {
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.httpAdditionalHeaders = ["User-Agent": "FreeDot/0.8.0"]
        return URLSession(configuration: c, delegate: RedirectGuard(), delegateQueue: nil)
    }()
    static let sizeLimit = 10_000_000
    struct Failure: LocalizedError {
        var status: Int
        var errorDescription: String? {
            switch status {
            case 401: return "GitHub rejected the token"
            case 403, 429: return "Rate limited, try again later"
            case 404: return "Not found"
            default: return "Server error \(status)"
            }
        }
    }
    #if DEBUG
        @MainActor static var requestCount = 0
    #endif
    /// Parsing a whole page takes long enough to drop a frame, so it happens off the main thread.
    static func page<T: Sendable>(_ url: String, _ parse: @escaping @Sendable (String) -> T) async throws -> T
    {
        let data = try await get(url)
        return await Task.detached { parse(String(decoding: data, as: UTF8.self)) }.value
    }
    /// The only place in the app that touches the network.
    static func get(_ url: String, headers: [String: String] = [:]) async throws -> Data {
        #if DEBUG
            await MainActor.run { requestCount += 1 }
        #endif
        guard let u = URL(string: url) else { throw URLError(.badURL) }
        var r = URLRequest(url: u)
        headers.forEach { r.setValue($1, forHTTPHeaderField: $0) }
        let (data, response) = try await session.data(for: r)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw Failure(status: status) }
        guard data.count <= sizeLimit else { throw URLError(.dataLengthExceedsMaximum) }
        return data
    }
}
