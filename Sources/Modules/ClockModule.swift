import SwiftUI

struct City: Codable, Identifiable, Equatable {
    var name: String
    var zone: String
    var id: String { name + "|" + zone }
    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .current }
}

enum ClockMath {
    static func time(_ date: Date, _ tz: TimeZone) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        f.setLocalizedDateFormatFromTemplate("jmm")
        return f.string(from: date)
    }
    static func hour(_ date: Date, _ tz: TimeZone) -> Double {
        var c = Calendar(identifier: .gregorian); c.timeZone = tz
        let p = c.dateComponents([.hour, .minute], from: date)
        return Double(p.hour!) + Double(p.minute!) / 60
    }
    /// Whole calendar days between here and there: -1, 0 or 1.
    static func dayShift(_ date: Date, _ tz: TimeZone, home: TimeZone = .current) -> Int {
        var h = Calendar(identifier: .gregorian); h.timeZone = home
        var t = h; t.timeZone = tz
        var utc = h; utc.timeZone = TimeZone(identifier: "UTC")!
        let a = utc.date(from: h.dateComponents([.year, .month, .day], from: date))!
        let b = utc.date(from: t.dateComponents([.year, .month, .day], from: date))!
        return Int((b.timeIntervalSince(a) / 86400).rounded())
    }
    static func difference(_ date: Date, _ tz: TimeZone, home: TimeZone = .current) -> String {
        let m = (tz.secondsFromGMT(for: date) - home.secondsFromGMT(for: date)) / 60
        if m == 0 { return "Same time" }
        let sign = m > 0 ? "+" : "−", a = abs(m)
        return a % 60 == 0 ? "\(sign)\(a / 60)h" : "\(sign)\(a / 60)h \(a % 60)m"
    }
    static func detail(_ date: Date, _ tz: TimeZone, home: TimeZone = .current) -> String {
        let d = dayShift(date, tz, home: home)
        let day = d == 0 ? "" : (d > 0 ? "Tomorrow, " : "Yesterday, ")
        return day + difference(date, tz, home: home)
    }
}

enum CityIndex {
    /// Cities people search for that the system time zone list leaves out.
    static let extra: [(String, String)] = [
        ("San Francisco", "America/Los_Angeles"), ("Seattle", "America/Los_Angeles"),
        ("San Diego", "America/Los_Angeles"), ("Las Vegas", "America/Los_Angeles"),
        ("Austin", "America/Chicago"), ("Dallas", "America/Chicago"), ("Houston", "America/Chicago"),
        ("Miami", "America/New_York"), ("Boston", "America/New_York"), ("Atlanta", "America/New_York"),
        ("Washington DC", "America/New_York"), ("Philadelphia", "America/New_York"),
        ("Montreal", "America/Toronto"), ("Rio de Janeiro", "America/Sao_Paulo"),
        ("Mumbai", "Asia/Kolkata"), ("Delhi", "Asia/Kolkata"), ("Bengaluru", "Asia/Kolkata"),
        ("Chennai", "Asia/Kolkata"), ("Hyderabad", "Asia/Kolkata"), ("Kolkata", "Asia/Kolkata"),
        ("Beijing", "Asia/Shanghai"), ("Shenzhen", "Asia/Shanghai"), ("Osaka", "Asia/Tokyo"),
        ("Abu Dhabi", "Asia/Dubai"), ("Doha", "Asia/Qatar"), ("Tel Aviv", "Asia/Jerusalem"),
        ("Bali", "Asia/Makassar"), ("Hanoi", "Asia/Bangkok"), ("Islamabad", "Asia/Karachi"),
        ("Barcelona", "Europe/Madrid"), ("Milan", "Europe/Rome"), ("Munich", "Europe/Berlin"),
        ("Frankfurt", "Europe/Berlin"), ("Geneva", "Europe/Zurich"), ("Edinburgh", "Europe/London"),
        ("Manchester", "Europe/London"), ("Cape Town", "Africa/Johannesburg"),
        ("Canberra", "Australia/Sydney"), ("Wellington", "Pacific/Auckland"),
    ]
    static let all: [City] = {
        var out = extra.map { City(name: $0.0, zone: $0.1) }
        var names = Set(out.map { $0.name.lowercased() })
        for z in TimeZone.knownTimeZoneIdentifiers where z.contains("/") {
            let n = z.split(separator: "/").last!.replacingOccurrences(of: "_", with: " ")
            if names.insert(n.lowercased()).inserted { out.append(City(name: n, zone: z)) }
        }
        return out.sorted { $0.name < $1.name }
    }()
    static func search(_ q: String) -> [City] {
        let q = q.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        let opts: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let starts = all.filter { $0.name.range(of: q, options: opts.union(.anchored)) != nil }
        let rest = all.filter { c in !starts.contains(c) && c.name.range(of: q, options: opts) != nil }
        return Array((starts + rest).prefix(4))
    }
}

final class ClockStore: ObservableObject {
    @Published var cities: [City] { didSet { save() } }
    @Published var pinned: String { didSet { save() } }
    @Published var query = ""
    @Published private(set) var removed: (city: City, index: Int, wasPinned: Bool)?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: "clock.cities").flatMap { try? JSONDecoder().decode([City].self, from: $0) }
        let list = saved ?? Self.starter
        cities = list
        pinned = defaults.string(forKey: "clock.pinned") ?? (list.dropFirst().first ?? list.first)?.id ?? ""
    }
    static var home: City {
        let z = TimeZone.current.identifier
        return City(name: z.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? "Home", zone: z)
    }
    static var starter: [City] {
        [home, City(name: "London", zone: "Europe/London"), City(name: "Tokyo", zone: "Asia/Tokyo")]
    }
    var pinnedCity: City? { cities.first { $0.id == pinned } ?? cities.first }
    func add(_ c: City) { removed = nil; if !cities.contains(c) { cities.append(c) } }
    func remove(_ c: City) {
        guard let i = cities.firstIndex(of: c) else { return }
        removed = (c, i, pinned == c.id)
        cities.remove(at: i)
    }
    func forgetRemoved() { removed = nil }
    func undoRemove() {
        guard let r = removed else { return }
        cities.insert(r.city, at: min(r.index, cities.count))
        if r.wasPinned { pinned = r.city.id }
        removed = nil
    }
    private func save() {
        defaults.set(try? JSONEncoder().encode(cities), forKey: "clock.cities")
        defaults.set(pinned, forKey: "clock.pinned")
    }
}

struct ClockModule: NotchModule {
    let id = "clock", title = "World clock", icon = "globe"
    let store: ClockStore, weather: WeatherStore
    let credit: (text: String, url: URL)? = ("Weather by Open-Meteo.com", URL(string: "https://open-meteo.com/")!)
    init() {
        let d = CommandLine.arguments.contains("--uitest") ? UserDefaults(suiteName: "notch.uitest")! : .standard
        store = ClockStore(defaults: d)
        weather = WeatherStore(defaults: d)
    }
    func start() { weather.start(with: store) }
    func leading() -> AnyView { AnyView(ClockWing(store: store, weather: weather, showsTime: false)) }
    func trailing() -> AnyView { AnyView(ClockWing(store: store, weather: weather, showsTime: true)) }
    func panel() -> AnyView { AnyView(ClockPanel(store: store, weather: weather)) }
}

private struct ClockWing: View {
    @ObservedObject var store: ClockStore
    @ObservedObject var weather: WeatherStore
    let showsTime: Bool
    var body: some View {
        TimelineView(.everyMinute) { t in
            let c = store.pinnedCity ?? ClockStore.home   // never leave the notch blank
            HStack(spacing: 5) {
                if showsTime {
                    Text(ClockMath.time(t.date, c.timeZone)).foregroundStyle(.white)
                } else {
                    Text(c.name).foregroundStyle(.white.opacity(0.65))
                    if let w = weather.weather(for: c, at: Date()) {
                        Text(w.temperature).foregroundStyle(.white).accessibilityLabel("\(w.temperature), \(w.look.name)")
                    }
                }
            }
            .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1)
        }
    }
}

struct ClockPanel: View {
    @ObservedObject var store: ClockStore
    @ObservedObject var weather: WeatherStore
    @EnvironmentObject var notch: NotchState
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if notch.editing { search } else { cards }
        }
        .onChange(of: notch.editing) { _, on in
            if !on { store.query = "" }
            focused = on
        }
        .onChange(of: notch.isOpen) { _, open in if open { weather.refreshIfNeeded() } else { store.forgetRemoved() } }
    }

    private var cards: some View {
        TimelineView(.everyMinute) { t in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(store.cities) { c in
                        if store.removed?.index == store.cities.firstIndex(of: c) { undoCard }
                        CityCard(city: c, date: t.date, weather: weather.weather(for: c, at: Date()), pinned: store.pinnedCity == c,
                                 pin: { store.pinned = c.id }, remove: { store.remove(c) })
                    }
                    if let gone = store.removed, gone.index >= store.cities.count { undoCard }
                    Button { notch.editing = true } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "plus").font(.system(size: 16, weight: .semibold))
                            Text("Add city").font(.system(size: 11))
                        }
                        .foregroundStyle(.white.opacity(0.7)).frame(width: 84, height: 108)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if store.cities.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("No cities yet").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                            Button("Use the starter cities") {
                                store.cities = ClockStore.starter
                                store.pinned = ClockStore.starter[1].id
                            }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.orange)
                        }.padding(.leading, 8)
                    }
                }
            }.frame(height: 108)
        }
    }

    /// Takes the removed city's place until the notch closes.
    private var undoCard: some View {
        Button { store.undoRemove() } label: {
            VStack(spacing: 6) {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 16, weight: .semibold))
                Text("Undo remove").font(.system(size: 11, weight: .medium))
                Text(store.removed?.city.name ?? "").font(.system(size: 11)).lineLimit(1)
            }
            .foregroundStyle(.orange).frame(width: 110, height: 108)
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var search: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.6))
                TextField("Search for a city", text: $store.query).textFieldStyle(.plain).focused($focused)
                    .foregroundStyle(.white)
                    .onSubmit { if let c = CityIndex.search(store.query).first { choose(c) } }
                Button("Done") { notch.editing = false }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.7))
            }
            .font(.system(size: 13)).padding(.horizontal, 12).frame(height: 34)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            let hits = CityIndex.search(store.query)
            HStack(spacing: 8) {
                ForEach(hits) { c in
                    Button { choose(c) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                            Text(ClockMath.time(Date(), c.timeZone)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65))
                        }
                        .foregroundStyle(.white).padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                if hits.isEmpty {
                    Text(store.query.isEmpty ? "Type a city name, then press Return." : "No match. Try a bigger city nearby.")
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity, minHeight: 68)
                }
            }
        }.frame(height: 108, alignment: .top)
        .onAppear { focused = true }
    }

    private func choose(_ c: City) { store.add(c); notch.editing = false }
}

private struct CityCard: View {
    let city: City, date: Date, weather: Weather?, pinned: Bool
    let pin: () -> Void, remove: () -> Void
    @State private var hover = false

    var body: some View {
        let h = ClockMath.hour(date, city.timeZone)
        Button(action: pin) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(city.name).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    if let w = weather {
                        Spacer(minLength: 2)
                        Text(w.temperature).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                            .fixedSize().opacity(hover ? 0 : 1)   // the remove button goes here
                    }
                }
                Spacer()
                Text(ClockMath.time(date, city.timeZone))
                    .font(.system(size: 23, weight: .semibold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 4) {
                    Text(ClockMath.detail(date, city.timeZone)).font(.system(size: 11)).opacity(0.85)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                    Image(systemName: weather?.look.icon ?? (h >= 6 && h < 19 ? "sun.max.fill" : "moon.fill"))
                        .font(.system(size: 13)).accessibilityLabel(weather?.look.name ?? "")
                }
            }
            .foregroundStyle(.white).padding(12).frame(width: 138, height: 108, alignment: .leading)
            .background(LinearGradient(colors: Self.sky(h, gloom: weather?.gloom ?? 0), startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(pinned ? 0.75 : 0), lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help((weather.map { "\($0.look.name), \($0.temperature). " } ?? "") + "Click to show \(city.name) beside the notch")
        .overlay(alignment: .topTrailing) {
            if hover {
                Button(action: remove) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 15))
                        .foregroundStyle(.white, .black.opacity(0.55)).padding(7)
                }.buttonStyle(.plain).help("Remove \(city.name)")
            }
        }
        .onHover { hover = $0 }
    }

    /// Card color follows the sky at that city's local hour, grayer in bad weather.
    static func sky(_ h: Double, gloom: Double) -> [Color] {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color {
            let gray = (r + g + b) / 3 * 0.9
            func mix(_ v: Double) -> Double { v + (gray - v) * gloom }
            return Color(red: mix(r), green: mix(g), blue: mix(b) + 0.05 * gloom)
        }
        switch h {
        case 5..<8:   return [c(0.27, 0.30, 0.55), c(0.78, 0.42, 0.36)]
        case 8..<17:  return [c(0.10, 0.38, 0.70), c(0.20, 0.50, 0.76)]
        case 17..<20: return [c(0.36, 0.22, 0.48), c(0.76, 0.36, 0.24)]
        default:      return [c(0.06, 0.08, 0.20), c(0.13, 0.16, 0.36)]
        }
    }
}
