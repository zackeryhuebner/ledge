import SwiftUI

struct WeatherTab: View {
    @ObservedObject private var weather = WeatherService.shared
    @ObservedObject private var prefs = Prefs.shared
    var body: some View {
        if !prefs.d.weatherEnabled {
            TurnOn(
                icon: "cloud.sun.fill", title: "Weather is off",
                detail:
                    "Turning it on sends the city you pick to open-meteo.com. Your location is never used."
            ) {
                prefs.d.weatherEnabled = true
                if prefs.d.place == nil { SettingsWindow.show(.weather) }
            }
        } else if let place = prefs.d.place {
            Group {
                if let f = weather.forecast {
                    content(f, place)
                } else if let e = weather.error {
                    EmptyState(
                        icon: "exclamationmark.triangle", title: "Couldn't load the weather", detail: e,
                        button: "Try again"
                    ) { weather.refresh(force: true) }
                } else {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }.onAppear { weather.refresh() }
        } else {
            EmptyState(icon: "mappin.and.ellipse", title: "Pick a city", button: "Open Settings") {
                SettingsWindow.show(.weather)
            }
        }
    }
    private func degrees(_ c: Double) -> String {
        "\(Int((prefs.d.fahrenheit ? c * 9 / 5 + 32 : c).rounded()))°"
    }
    private func content(_ f: Forecast, _ place: Place) -> some View {
        let now = Parse.weather(f.code, day: f.isDay)
        return HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name.components(separatedBy: ", ").first ?? place.name).font(
                    .system(size: 13, weight: .semibold)
                ).lineLimit(1)
                HStack(spacing: 10) {
                    Text(degrees(f.temperature)).font(.system(size: 42, weight: .bold))
                    Image(systemName: now.icon).symbolRenderingMode(.multicolor).font(.system(size: 28))
                }
                Text("\(now.text) · feels like \(degrees(f.feelsLike))").font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                Text(
                    "Humidity \(f.humidity)% · Wind \(prefs.d.fahrenheit ? "\(Int((f.wind * 0.621371).rounded())) mph" : "\(Int(f.wind.rounded())) km/h")"
                ).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                Spacer(minLength: 0)
                Button("Weather data by Open-Meteo.com") { openLink("https://open-meteo.com/") }.buttonStyle(
                    .plain
                ).font(.system(size: 9)).foregroundStyle(.white.opacity(0.4))
            }.frame(width: 205, alignment: .leading)
            HStack(spacing: 6) {
                ForEach(Array(f.days.enumerated()), id: \.offset) { i, d in
                    let w = Parse.weather(d.code)
                    VStack(spacing: 6) {
                        Text(i == 0 ? "Today" : weekday(d.date)).font(.system(size: 11, weight: .semibold))
                        Image(systemName: w.icon).symbolRenderingMode(.multicolor).font(.system(size: 18))
                            .frame(height: 22).help(w.text)
                        Text(degrees(d.high)).font(.system(size: 14, weight: .bold))
                        Text(degrees(d.low)).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                        Text(d.rain >= 10 ? "\(d.rain)%" : " ").font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.cyan)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).card()
                }
            }
        }
    }
    private func weekday(_ s: String) -> String {
        (try? Date(s, strategy: .iso8601.year().month().day()))?.formatted(
            Date.FormatStyle(timeZone: .gmt).weekday(.abbreviated)) ?? ""
    }
}
