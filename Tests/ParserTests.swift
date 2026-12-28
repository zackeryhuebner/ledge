import Foundation

@main struct Tests {
    static func main() throws {
        var failed = 0
        func check(_ ok: Bool, _ name: String) {
            print(ok ? "ok    \(name)" : "FAIL  \(name)")
            if !ok { failed += 1 }
        }

        let grid = """
            <td data-ix="1" data-date="2026-01-03" id="c-1" data-level="0" class="d"></td>
            <td data-ix="0" data-date="2026-01-01" id="c-2" data-level="4" class="d"></td>
            <td data-ix="0" data-date="2026-01-02" id="c-3" data-level="1" class="d"></td>
            <tool-tip id="t" for="c-2" popover="manual">1,204 contributions on January 1st.</tool-tip>
            <tool-tip id="t" for="c-3" popover="manual">1 contribution on January 2nd.</tool-tip>
            <tool-tip id="t" for="c-1" popover="manual">No contributions on January 3rd.</tool-tip>
            """
        let days = Parse.contributions(grid)
        check(days.map(\.date) == ["2026-01-01", "2026-01-02", "2026-01-03"], "grid days are in date order")
        check(days.map(\.count) == [1204, 1, 0], "grid counts, with thousands separator")
        check(Parse.streak(days) == 2, "a blank today keeps the streak")
        check(
            Parse.streak(days + [GridDay(date: "2026-01-04", level: 0, count: 0)]) == 0,
            "a blank yesterday ends the streak")
        check(Parse.streak([]) == 0, "empty grid has no streak")

        let rss = """
            <rss><channel><title>Site</title><item><title><![CDATA[A &amp; B]]></title><link>https://a.example/1</link>
            <pubDate>Mon, 28 Dec 2026 10:00:00 +0000</pubDate><media><title>wrong</title></media></item>
            <item><title>No link</title></item></channel></rss>
            """
        let items = Parse.feed(Data(rss.utf8))
        check(
            items.count == 1 && items.first?.title == "A & B" && items.first?.link == "https://a.example/1",
            "RSS item, nested title ignored")
        check(items.first?.date == Date(timeIntervalSince1970: 1_798_452_000), "RSS date")
        let atom = """
            <feed><title>Site</title><entry><title>It&#8217;s here</title><link rel="self" href="https://a.example/self"/><link rel="alternate" href="https://a.example/2"/>
            <author><name>x</name></author><published>2026-12-28T10:00:00+00:00</published></entry></feed>
            """
        let entry = Parse.feed(Data(atom.utf8)).first
        check(
            entry?.title == "It’s here" && entry?.link == "https://a.example/2" && entry?.date != nil,
            "Atom entry")
        check(Parse.feed(Data("not xml".utf8)).isEmpty, "bad feed gives nothing")

        let weather = """
            {"current":{"temperature_2m":9.9,"apparent_temperature":7.6,"relative_humidity_2m":80,"wind_speed_10m":9.7,"weather_code":1,"is_day":0},
            "daily":{"time":["2026-12-28","2026-12-29"],"weather_code":[61,null],"temperature_2m_max":[12.2,10],"temperature_2m_min":[9.1,8],"precipitation_probability_max":[null,18]}}
            """
        let f = try Parse.forecast(Data(weather.utf8))
        check(
            f.temperature == 9.9 && !f.isDay && f.days.count == 1 && f.days[0].rain == 0,
            "forecast, skipping a day with gaps")
        let found = try Parse.places(
            Data(
                #"{"results":[{"name":"Paris","latitude":48.85341,"longitude":2.3488,"admin1":"Paris","country":"France"}]}"#
                    .utf8))
        check(
            found == [Place(name: "Paris, France", latitude: 48.85, longitude: 2.35)],
            "city search, rounded and without repeats")
        check(try Parse.places(Data("{}".utf8)).isEmpty, "unknown city gives nothing")

        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var dot = DotState()
        dot.updated = start
        let month = dot.caughtUp(to: start.addingTimeInterval(30 * 86400))
        check(
            [month.food, month.fun, month.energy].allSatisfy { $0 == DotState.lowest },
            "a month away leaves Dot low but never worse")
        check(
            dot.caughtUp(to: start.addingTimeInterval(-9999)) == dot, "turning the clock back changes nothing"
        )
        check(
            dot.caughtUp(to: start.addingTimeInterval(5 * 3600)).food < dot.food,
            "Dot gets hungry over an afternoon")
        dot.energy = 0.2
        dot.asleep = true
        check(dot.caughtUp(to: start.addingTimeInterval(1800)).asleep, "half an hour in, still napping")
        let rested = dot.caughtUp(to: start.addingTimeInterval(3600.5))
        check(!rested.asleep && rested.energy > 0.95, "after an hour Dot wakes up rested")
        dot = DotState()
        dot.treats = 0
        let before = dot
        dot.giveTreat()
        check(dot == before, "no treats left does nothing")

        let steps = (0..<20_000).map { DotWalk.at(Double($0) / 30, crossing: 9) }
        check(steps.allSatisfy { (0...1).contains($0.x) }, "Dot stays on his stage")
        check(zip(steps, steps.dropFirst()).allSatisfy { abs($0.x - $1.x) < 0.005 }, "and never teleports")
        check(
            steps.contains { $0.isWalking } && steps.contains { !$0.isWalking }, "he walks and takes breaks")

        // Saved live pages, when a folder is given.
        if CommandLine.arguments.count > 1 {
            let dir = URL(fileURLWithPath: CommandLine.arguments[1])
            func file(_ n: String) throws -> Data { try Data(contentsOf: dir.appendingPathComponent(n)) }
            let live = Parse.contributions(String(decoding: try file("contributions.html"), as: UTF8.self))
            check(
                live.count >= 365 && live.contains { $0.count > 0 },
                "live contribution page: \(live.count) days")
            let t = Parse.trending(String(decoding: try file("trending.html"), as: UTF8.self))
            check(
                t.count >= 5 && t.allSatisfy { !$0.stars.isEmpty && $0.name.contains("/") },
                "live trending page: \(t.count) repos, first \(t.first?.name ?? "-"), today \(t.first?.today ?? "-")"
            )
            check(
                try Parse.forecast(try file("forecast.json")).days.count == 6
                    && !(try Parse.places(try file("geo.json"))).isEmpty, "live weather and city search")
            for n in ["verge.xml", "ars.xml"] {
                let f = Parse.feed(try file(n))
                check(f.count >= 5 && f.allSatisfy { $0.date != nil }, "live \(n): \(f.count) items")
            }
        }
        print(failed == 0 ? "All passed" : "\(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
