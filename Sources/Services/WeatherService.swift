import SwiftUI

@MainActor final class WeatherService: ObservableObject {
    static let shared = WeatherService()
    @Published private(set) var forecast: Forecast?
    @Published private(set) var error: String?
    @Published private(set) var loading = false
    private var loadedFor: Place?
    private var loadedAt = Date.distantPast

    /// Uses the city you picked. The app never asks macOS for your location.
    func refresh(force: Bool = false) {
        let p = Prefs.shared.d
        guard p.weatherEnabled, let place = p.place, !loading else { return }
        if place != loadedFor { forecast = nil }
        guard force || place != loadedFor || Date().timeIntervalSince(loadedAt) > 1200 else { return }
        loading = true
        Task {
            do {
                forecast = try Parse.forecast(
                    try await Web.get(
                        "https://api.open-meteo.com/v1/forecast?latitude=\(place.latitude)&longitude=\(place.longitude)&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=6"
                    ))
                loadedFor = place
                loadedAt = Date()
                error = nil
            } catch { self.error = error.localizedDescription }
            loading = false
            // The city changed while this was loading.
            if error == nil, let now = Prefs.shared.d.place, now != place { refresh() }
        }
    }

    static func search(_ name: String) async throws -> [Place] {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [URLQueryItem(name: "name", value: name), URLQueryItem(name: "count", value: "6")]
        return try Parse.places(try await Web.get(c.url!.absoluteString))
    }
}
