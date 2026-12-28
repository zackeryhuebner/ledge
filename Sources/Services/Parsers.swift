import Foundation

// Pure parsing, kept free of UI and networking so Tests/ can check it.

struct GridDay: Equatable {
    var date: String
    var level: Int
    var count: Int
}
struct TrendingRepo: Equatable, Identifiable {
    var id: String { name }
    var name: String, summary: String, language: String, stars: String, today: String
}
struct FeedEntry: Equatable {
    var title: String
    var link: String
    var date: Date?
}

/// A city picked from search. Coordinates are rounded to about a kilometre.
struct Place: Codable, Equatable, Hashable {
    var name: String
    var latitude: Double
    var longitude: Double
}
struct Forecast: Equatable {
    struct Day: Equatable { var date: String, code: Int, high: Double, low: Double, rain: Int }
    var temperature: Double, feelsLike: Double, humidity: Int, wind: Double, code: Int, isDay: Bool
    var days: [Day]
}

enum Parse {
    /// Open-Meteo forecast, always requested in Celsius and km/h.
    static func forecast(_ data: Data) throws -> Forecast {
        struct Reply: Decodable {
            struct Current: Decodable {
                var temperature_2m, apparent_temperature, relative_humidity_2m, wind_speed_10m: Double
                var weather_code, is_day: Int
            }
            struct Daily: Decodable {
                var time: [String]
                var weather_code: [Int?]
                var temperature_2m_max, temperature_2m_min, precipitation_probability_max: [Double?]
            }
            var current: Current, daily: Daily
        }
        let r = try JSONDecoder().decode(Reply.self, from: data), d = r.daily
        let n = min(
            d.time.count, d.weather_code.count, d.temperature_2m_max.count, d.temperature_2m_min.count,
            d.precipitation_probability_max.count)
        let days = (0..<n).compactMap { i -> Forecast.Day? in
            guard let code = d.weather_code[i], let high = d.temperature_2m_max[i],
                let low = d.temperature_2m_min[i]
            else { return nil }
            return .init(
                date: d.time[i], code: code, high: high, low: low,
                rain: Int(d.precipitation_probability_max[i] ?? 0))
        }
        return Forecast(
            temperature: r.current.temperature_2m, feelsLike: r.current.apparent_temperature,
            humidity: Int(r.current.relative_humidity_2m),
            wind: r.current.wind_speed_10m, code: r.current.weather_code, isDay: r.current.is_day == 1,
            days: days)
    }

    static func places(_ data: Data) throws -> [Place] {
        struct Reply: Decodable {
            struct Item: Decodable {
                var name: String
                var latitude, longitude: Double
                var admin1, country: String?
            }
            var results: [Item]?
        }
        return (try JSONDecoder().decode(Reply.self, from: data).results ?? []).map { i in
            Place(
                name: [i.name, i.admin1, i.country].compactMap { $0 }.reduce(into: [String]()) {
                    if !$0.contains($1) { $0.append($1) }
                }.joined(separator: ", "),
                latitude: (i.latitude * 100).rounded() / 100, longitude: (i.longitude * 100).rounded() / 100)
        }
    }

    /// WMO weather codes: https://open-meteo.com/en/docs
    static func weather(_ code: Int, day: Bool = true) -> (text: String, icon: String) {
        switch code {
        case 0: return ("Clear", day ? "sun.max.fill" : "moon.stars.fill")
        case 1, 2: return ("Partly cloudy", day ? "cloud.sun.fill" : "cloud.moon.fill")
        case 3: return ("Cloudy", "cloud.fill")
        case 45, 48: return ("Fog", "cloud.fog.fill")
        case 51...57: return ("Drizzle", "cloud.drizzle.fill")
        case 61...67: return ("Rain", "cloud.rain.fill")
        case 71...77, 85, 86: return ("Snow", "cloud.snow.fill")
        case 80...82: return ("Showers", "cloud.heavyrain.fill")
        case 95...99: return ("Thunderstorm", "cloud.bolt.rain.fill")
        default: return ("Unknown", "questionmark.circle")
        }
    }

    static func matches(_ pattern: String, _ text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return []
        }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map {
                m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0))
            }
        }
    }

    static func plain(_ html: String) -> String {
        var s = html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for m in matches("&#(x?)([0-9a-fA-F]+);", s) {
            if let code = UInt32(m[2], radix: m[1].isEmpty ? 10 : 16), let scalar = Unicode.Scalar(code) {
                s = s.replacingOccurrences(of: m[0], with: String(scalar))
            }
        }
        for (k, v) in [
            ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&nbsp;", " "), ("&amp;", "&"),
        ] { s = s.replacingOccurrences(of: k, with: v) }
        return s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(
            in: .whitespaces)
    }

    /// The public contribution calendar at github.com/users/<name>/contributions.
    static func contributions(_ html: String) -> [GridDay] {
        var counts: [String: Int] = [:]
        for m in matches("<tool-tip[^>]*?for=\"([^\"]+)\"[^>]*>([^<]*)</tool-tip>", html) {
            let digits = m[2].prefix { $0.isNumber || $0 == "," }.filter(\.isNumber)
            counts[m[1]] = Int(digits) ?? 0
        }
        return matches("<td[^>]*data-date=\"[^>]*>", html).compactMap { m in
            guard let date = matches("data-date=\"([^\"]+)\"", m[0]).first?[1],
                let level = matches("data-level=\"(\\d)\"", m[0]).first.flatMap({ Int($0[1]) })
            else { return nil }
            let id = matches(" id=\"([^\"]+)\"", m[0]).first?[1] ?? ""
            return GridDay(date: date, level: level, count: counts[id] ?? 0)
        }.sorted { $0.date < $1.date }
    }

    /// Days in a row with contributions. A blank today does not break the run.
    static func streak(_ days: [GridDay]) -> Int {
        var list = days
        if list.last?.level == 0 { list.removeLast() }
        return list.reversed().prefix { $0.level > 0 }.count
    }

    static func trending(_ html: String) -> [TrendingRepo] {
        html.components(separatedBy: "<article class=\"Box-row\">").dropFirst().compactMap { chunk in
            guard let heading = matches("<h2.*?</h2>", chunk).first?[0],
                let path = matches("href=\"/([^\"/]+/[^\"/]+)\"", heading).first?[1]
            else { return nil }
            let summary = matches("<p[^>]*>(.*?)</p>", chunk).first.map { plain($0[1]) } ?? ""
            let language = matches("itemprop=\"programmingLanguage\">([^<]*)<", chunk).first?[1] ?? ""
            let stars = matches("/stargazers\"[^>]*>(.*?)</a>", chunk).first.map { plain($0[1]) } ?? ""
            let today = matches("([0-9,]+) stars? today", chunk).first?[1] ?? ""
            return TrendingRepo(
                name: path, summary: summary, language: plain(language), stars: stars, today: today)
        }
    }

    static func feed(_ data: Data) -> [FeedEntry] {
        let delegate = FeedDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.entries
    }

    static func date(_ s: String) -> Date? {
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return d }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return f.date(from: s)
    }
}

/// Reads both RSS <item> and Atom <entry>.
private final class FeedDelegate: NSObject, XMLParserDelegate {
    var entries: [FeedEntry] = []
    private var current: FeedEntry?
    private var text = ""
    private var depth = 0

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
        attributes a: [String: String]
    ) {
        text = ""
        if name == "item" || name == "entry" {
            current = FeedEntry(title: "", link: "", date: nil)
            depth = 0
            return
        }
        depth += 1
        if name == "link", let href = a["href"], current != nil, a["rel"] == nil || a["rel"] == "alternate",
            current?.link.isEmpty == true
        {
            current?.link = href
        }
    }
    func parser(_ parser: XMLParser, foundCharacters s: String) { text += s }
    func parser(_ parser: XMLParser, foundCDATA d: Data) { text += String(data: d, encoding: .utf8) ?? "" }
    func parser(
        _ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?
    ) {
        if name == "item" || name == "entry" {
            if let c = current, !c.title.isEmpty, c.link.hasPrefix("http") { entries.append(c) }
            current = nil
            return
        }
        defer {
            depth -= 1
            text = ""
        }
        guard current != nil, depth == 1 else { return }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "title": current?.title = Parse.plain(value)
        case "link" where current?.link.isEmpty == true: current?.link = value
        case "pubDate", "published": current?.date = Parse.date(value)
        case "updated" where current?.date == nil: current?.date = Parse.date(value)
        default: break
        }
    }
}
