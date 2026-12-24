import SwiftUI
import AppKit
import Combine

/// Current conditions from Open-Meteo (https://open-meteo.com): no account or
/// key, free for non-commercial use, and credit is required (CC BY 4.0).
struct Weather: Equatable {
    var celsius: Double
    var code: Int            // WMO weather code
    var isDay: Bool
    var fetched: Date

    /// Follows the temperature unit chosen in System Settings.
    var temperature: String {
        Measurement(value: celsius, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .narrow, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
    func isFresh(at now: Date) -> Bool { now.timeIntervalSince(fetched) < 3 * 3600 }

    var look: (icon: String, name: String) {
        switch code {
        case 0:            return (isDay ? "sun.max.fill" : "moon.stars.fill", "Clear")
        case 1, 2:         return (isDay ? "cloud.sun.fill" : "cloud.moon.fill", "Partly cloudy")
        case 3:            return ("cloud.fill", "Cloudy")
        case 45, 48:       return ("cloud.fog.fill", "Fog")
        case 51...57:      return ("cloud.drizzle.fill", "Drizzle")
        case 61...67:      return ("cloud.rain.fill", "Rain")
        case 71...77:      return ("cloud.snow.fill", "Snow")
        case 80...82:      return ("cloud.heavyrain.fill", "Showers")
        case 85, 86:       return ("cloud.snow.fill", "Snow showers")
        case 95...99:      return ("cloud.bolt.rain.fill", "Thunderstorm")
        default:           return ("cloud.fill", "Unknown")
        }
    }
    /// How much gray to mix into the card's sky.
    var gloom: Double {
        switch code {
        case 0...2: return 0
        case 3, 45, 48, 51...57: return 0.55
        default: return 0.75
        }
    }
}

struct Place: Codable, Equatable { var lat: Double, lon: Double }

enum OpenMeteo {
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        return URLSession(configuration: c)
    }()

    struct Found: Decodable { var results: [Hit]? }
    struct Hit: Decodable { var latitude: Double, longitude: Double, timezone: String?, population: Int? }
    struct Forecast: Decodable {
        struct Current: Decodable { var temperature_2m: Double, weather_code: Int, is_day: Int }
        var current: Current
    }

    private static func get(_ base: String, _ query: [String: String]) async throws -> Data {
        var u = URLComponents(string: base)!
        u.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        let (data, response) = try await session.data(from: u.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    /// Many places share a name, so only accept one in the city's own time zone.
    static func choose(_ hits: [Hit], for city: City, at now: Date = Date()) -> Place? {
        let exact = hits.filter { $0.timezone == city.zone }
        let offset = city.timeZone.secondsFromGMT(for: now)
        let near = hits.filter { h in   // the same zone can have two names
            h.timezone.flatMap(TimeZone.init(identifier:))?.secondsFromGMT(for: now) == offset
        }
        let pool = exact.isEmpty ? near : exact
        return pool.max { ($0.population ?? 0) < ($1.population ?? 0) }.map { Place(lat: $0.latitude, lon: $0.longitude) }
    }

    static func locate(_ city: City) async throws -> Place? {
        let name = city.name == "Washington DC" ? "Washington" : city.name
        let data = try await get("https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "10", "language": "en"])
        return choose(try JSONDecoder().decode(Found.self, from: data).results ?? [], for: city)
    }

    /// One place comes back as an object, several as a list.
    static func parse(_ data: Data, at now: Date) throws -> [Weather] {
        let d = JSONDecoder()
        let all: [Forecast]
        if let list = try? d.decode([Forecast].self, from: data) { all = list }
        else { all = [try d.decode(Forecast.self, from: data)] }
        return all.map { Weather(celsius: $0.current.temperature_2m, code: $0.current.weather_code, isDay: $0.current.is_day == 1, fetched: now) }
    }

    static func current(_ places: [Place]) async throws -> [Weather] {
        let list = { (k: (Place) -> Double) in places.map { String(format: "%.3f", k($0)) }.joined(separator: ",") }
        let data = try await get("https://api.open-meteo.com/v1/forecast",
                                 ["latitude": list(\.lat), "longitude": list(\.lon), "current": "temperature_2m,weather_code,is_day"])
        let out = try parse(data, at: Date())
        guard out.count == places.count else { throw URLError(.cannotParseResponse) }
        return out
    }
}

/// Keeps weather for the listed cities. Failures are quiet: the clocks work
/// without it, and the last reading stays until it is three hours old.
final class WeatherStore: ObservableObject {
    @Published var byCity: [String: Weather] = [:]
    private var places: [String: Place]
    private var cities: [City] = []
    private var task: Task<Void, Never>?
    private var watching: Set<AnyCancellable> = []
    private var lastTry = Date.distantPast
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        places = defaults.data(forKey: "weather.places").flatMap { try? JSONDecoder().decode([String: Place].self, from: $0) } ?? [:]
    }

    func weather(for c: City, at now: Date) -> Weather? { byCity[c.id].flatMap { $0.isFresh(at: now) ? $0 : nil } }

    func start(with store: ClockStore) {
        store.$cities.sink { [weak self] list in
            guard let self else { return }
            self.cities = list
            if list.contains(where: { self.byCity[$0.id] == nil }) { self.refresh() }
        }.store(in: &watching)
        Timer.publish(every: 30 * 60, tolerance: 120, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.refresh() }.store(in: &watching)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .delay(for: .seconds(8), scheduler: RunLoop.main)   // give Wi-Fi time to reconnect
            .sink { [weak self] _ in self?.refresh() }.store(in: &watching)
    }

    /// Called when the notch opens: retry if something is missing or old.
    func refreshIfNeeded() {
        guard !watching.isEmpty, Date().timeIntervalSince(lastTry) > 60 else { return }
        let old = cities.contains { c in byCity[c.id].map { Date().timeIntervalSince($0.fetched) > 30 * 60 } ?? true }
        if old { refresh() }
    }

    private func refresh() {
        guard !cities.isEmpty else { return }
        lastTry = Date()
        task?.cancel()
        let list = cities, known = places
        task = Task { [weak self] in
            let (found, fresh) = await Self.load(list, known: known)
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in self?.finish(found, fresh) }
        }
    }

    static func load(_ list: [City], known: [String: Place]) async -> ([String: Place], [String: Weather]) {
        var found = known
        for c in list where found[c.id] == nil {
            if let p = try? await OpenMeteo.locate(c) { found[c.id] = p }
        }
        let ready = list.compactMap { c in found[c.id].map { (c.id, $0) } }
        guard !ready.isEmpty, let now = try? await OpenMeteo.current(ready.map(\.1)) else { return (found, [:]) }
        return (found, Dictionary(zip(ready.map(\.0), now), uniquingKeysWith: { a, _ in a }))
    }

    private func finish(_ found: [String: Place], _ fresh: [String: Weather]) {
        if found != places {
            places = found
            defaults.set(try? JSONEncoder().encode(found), forKey: "weather.places")
        }
        byCity.merge(fresh) { _, new in new }
    }
}
