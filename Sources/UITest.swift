import AppKit

/// Drives the real window with made-up pointer positions and saves pictures of it.
func runUITest(_ app: AppDelegate, saveTo dir: String) {
    let s = app.state, f = app.panel.frame
    var failed: Int32 = 0
    func check(_ n: String, _ ok: Bool) { print(ok ? "PASS" : "FAIL", n); if !ok { failed += 1 } }
    func wait(_ t: Double) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }
    func snap(_ n: String) {
        let v = app.panel.contentView!, r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
        v.cacheDisplay(in: v.bounds, to: r)
        try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(n).png"))
    }
    let clock = allModules[0] as! ClockModule, store = clock.store
    store.cities = ClockStore.starter + [CityIndex.search("mumbai")[0]]
    store.pinned = ClockStore.starter[1].id
    DispatchQueue.main.async {
        let away = NSPoint(x: f.midX, y: f.minY - 200), notch = NSPoint(x: f.midX, y: f.maxY - 5)
        let screen = app.panel.screen!.frame
        print("window", f, "screen", screen, "notch", s.notch)
        check("Window touches the top edge, centered", f.maxY == screen.maxY && f.midX == screen.midX)
        app.track(at: away); wait(0.5); snap("closed")
        let was = store.pinned
        store.pinned = store.cities[3].id; wait(0.3); snap("closed-mumbai")
        let sf = CityIndex.search("san francisco")[0], list = store.cities
        store.cities.append(sf); store.pinned = sf.id; wait(0.3); snap("closed-sf")
        check("Long city name fits beside the notch", s.leading > 90 && s.leading < 190)
        let narrow = s.leading
        clock.weather.byCity[sf.id] = Weather(celsius: 38, code: 0, isDay: true, fetched: Date()); wait(0.3); snap("closed-sf-temp")
        check("Notch widens to show the temperature", s.leading > narrow + 15 && s.leading < 190)
        store.cities = list; store.pinned = list[3].id
        clock.weather.byCity[list[3].id] = Weather(celsius: 28, code: 0, isDay: true, fetched: Date()); wait(0.3); snap("closed-mumbai-temp")
        store.pinned = was; wait(0.3)
        check("Closed: clicks pass through", app.panel.ignoresMouseEvents && !s.isOpen)
        app.track(at: NSPoint(x: f.minX + 20, y: f.minY + 20))
        check("Empty area under closed notch does not open it", !s.isOpen)
        for (c, w) in zip(store.cities, [(-3.0, 73), (10.5, 3), (7, 0), (28.2, 1)]) {
            clock.weather.byCity[c.id] = Weather(celsius: w.0, code: w.1, isDay: c.name != "Tokyo", fetched: Date())
        }
        app.track(at: notch)
        for i in 1...6 { wait(0.05); snap("in\(i)") }
        wait(0.6); snap("open")
        check("Hover opens and accepts clicks", s.isOpen && !app.panel.ignoresMouseEvents)
        app.track(at: NSPoint(x: f.minX + 40, y: f.minY + 20))
        check("Stays open over the panel", s.isOpen)
        let normal = store.cities
        store.cities = [sf] + normal; clock.weather.byCity[sf.id] = Weather(celsius: 38, code: 95, isDay: false, fetched: Date())
        clock.weather.byCity[normal[1].id] = nil; wait(0.3); snap("weather-mixed")
        store.cities = normal
        store.remove(store.cities[1]); wait(0.3); snap("undo")
        let kept = store.cities; store.cities = []; wait(0.3); snap("empty"); store.cities = kept
        s.editing = true; wait(0.2); store.query = "san"; wait(0.4); snap("search")
        app.track(at: away); wait(0.35); app.track(at: away)
        check("Stays open while adding a city", s.isOpen)
        s.editing = false
        app.track(at: away); check("Short grace period on leaving", s.isOpen)
        wait(0.35); app.track(at: away)
        for i in 1...4 { wait(0.05); snap("out\(i)") }
        wait(0.5); snap("closed-again")
        check("Closes after leaving", !s.isOpen && app.panel.ignoresMouseEvents)
        // Same moves again without pictures, which would slow the frames down.
        for _ in 1...3 {
            for (name, p) in [("open", notch), ("close", away)] {
                if name == "close" { app.track(at: p); wait(0.3) }
                FrameTrace.frames = []; FrameTrace.on = true
                let start = CACurrentMediaTime()
                app.track(at: p); wait(0.8)
                FrameTrace.on = false; FrameTrace.report(name, since: start)
            }
        }
        exit(failed)
    }
}
