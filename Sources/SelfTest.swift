import Foundation

func runSelfTest() -> Int32 {
    var failed: Int32 = 0
    func check(_ name: String, _ ok: Bool) { print(ok ? "PASS" : "FAIL", name); if !ok { failed += 1 } }
    let ny = TimeZone(identifier: "America/New_York")!, tokyo = TimeZone(identifier: "Asia/Tokyo")!
    let india = TimeZone(identifier: "Asia/Kolkata")!, la = TimeZone(identifier: "America/Los_Angeles")!
    let iso = ISO8601DateFormatter()
    let winter = iso.date(from: "2026-12-24T17:00:00Z")!, summer = iso.date(from: "2026-07-01T17:00:00Z")!
    check("Tokyo is +14h in winter", ClockMath.difference(winter, tokyo, home: ny) == "+14h")
    check("Tokyo is +13h in summer", ClockMath.difference(summer, tokyo, home: ny) == "+13h")
    check("India keeps its half hour", ClockMath.difference(winter, india, home: ny) == "+10h 30m")
    check("Tokyo is tomorrow", ClockMath.dayShift(winter, tokyo, home: ny) == 1)
    check("LA is yesterday from Tokyo", ClockMath.dayShift(winter, la, home: tokyo) == -1)
    check("Year end rolls over", ClockMath.dayShift(iso.date(from: "2026-12-31T20:00:00Z")!, tokyo, home: ny) == 1)
    check("Every listed zone exists", CityIndex.all.allSatisfy { TimeZone(identifier: $0.zone) != nil })
    check("Search finds Mumbai", CityIndex.search("mum").first?.name == "Mumbai")
    check("Search ignores accents and case", CityIndex.search("SAO P").first?.zone == "America/Sao_Paulo")
    check("Nonsense finds nothing", CityIndex.search("zzzz").isEmpty)
    let suite = "notch.selftest", d = UserDefaults(suiteName: suite)!
    d.removePersistentDomain(forName: suite)
    let s = ClockStore(defaults: d), mumbai = CityIndex.search("mumbai")[0]
    s.add(mumbai); s.add(mumbai); s.pinned = mumbai.id
    let again = ClockStore(defaults: d)
    check("Added city is saved once", again.cities.filter { $0 == mumbai }.count == 1)
    check("Pinned city is saved", again.pinnedCity == mumbai)
    again.remove(mumbai)
    check("Removed city stays removed", !ClockStore(defaults: d).cities.contains(mumbai))
    let u = ClockStore(defaults: d), before = u.cities, pin = u.pinnedCity!
    u.pinned = pin.id; u.remove(pin); u.undoRemove()
    check("Undo restores order and pin", u.cities == before && u.pinnedCity == pin)
    let now = Date()
    func json(_ t: Double, _ c: Int) -> String { "{\"current\":{\"temperature_2m\":\(t),\"weather_code\":\(c),\"is_day\":1}}" }
    let one = try? OpenMeteo.parse(Data(json(28.2, 0).utf8), at: now)
    let two = try? OpenMeteo.parse(Data("[\(json(28.2, 0)),\(json(-4, 71))]".utf8), at: now)
    check("Reads weather for one city", one?.count == 1 && one?[0].celsius == 28.2)
    check("Reads weather for several cities", two?.count == 2 && two?[1].look.name == "Snow")
    check("Broken weather reply is rejected", (try? OpenMeteo.parse(Data("{}".utf8), at: now)) == nil)
    let london = City(name: "London", zone: "Europe/London")
    let ontario = OpenMeteo.Hit(latitude: 43, longitude: -81, timezone: "America/Toronto", population: 99_999_999)
    let england = OpenMeteo.Hit(latitude: 51.5, longitude: -0.1, timezone: "Europe/London", population: 8_961_989)
    check("Picks London in England, not Ontario", OpenMeteo.choose([ontario, england], for: london)?.lat == 51.5)
    check("No weather beats the wrong city", OpenMeteo.choose([ontario], for: london) == nil)
    let ws = WeatherStore(defaults: d)
    ws.byCity[london.id] = one![0]
    check("Recent weather shows", ws.weather(for: london, at: now.addingTimeInterval(2 * 3600)) != nil)
    check("Old weather is hidden", ws.weather(for: london, at: now.addingTimeInterval(4 * 3600)) == nil)
    d.removePersistentDomain(forName: suite)
    return failed
}

/// Flips the real login setting both ways and leaves it as it was.
func runLoginTest() -> Int32 {
    let login = LoginItem(), before = login.isOn
    print("before:", before)
    login.set(!before)
    let flipped = login.isOn == !before
    print(flipped ? "PASS" : "FAIL", "switch changes the setting", login.problem ?? "")
    login.set(before)
    let restored = login.isOn == before
    print(restored ? "PASS" : "FAIL", "setting put back")
    return flipped && restored ? 0 : 1
}

/// Asks the real service about a few cities.
func runWeatherTest() -> Never {
    Task {
        let list = ["mumbai", "washington dc", "san francisco", "reykjavik"].compactMap { CityIndex.search($0).first }
        let (_, w) = await WeatherStore.load(list, known: [:])
        for c in list { print(w[c.id] == nil ? "FAIL" : "PASS", c.name, w[c.id].map { "\($0.temperature) \($0.look.name)" } ?? "no weather") }
        exit(w.count == list.count ? 0 : 1)
    }
    RunLoop.main.run()
    exit(1)
}
