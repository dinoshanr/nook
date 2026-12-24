import QuartzCore

/// Records when each animation frame is computed. Only used by --uitest.
enum FrameTrace {
    static var on = false
    static var frames: [(time: Double, value: Double)] = []
    static func mark(_ v: Double) {
        guard on, frames.last?.value != v else { return }
        frames.append((CACurrentMediaTime(), v))
    }
    static func report(_ name: String, since start: Double) {
        let t = frames.map(\.time)
        let gaps = zip(t.dropFirst(), t).map { ($0 - $1) * 1000 }.sorted()
        guard let worst = gaps.last else { print("TIMING", name, "no frames"); return }
        print("TIMING", name, String(format: "frames %d, first after %.0f ms, typical gap %.1f ms, longest gap %.1f ms",
              t.count, (t[0] - start) * 1000, gaps[gaps.count / 2], worst))
    }
}
