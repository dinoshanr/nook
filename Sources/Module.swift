import SwiftUI

/// Everything the notch can show is a module. To add a feature:
/// 1. Make a new file in Sources/Modules with a class that conforms to this.
/// 2. Add it to `allModules` below. A tab for it appears by itself.
protocol NotchModule {
    var id: String { get }
    var title: String { get }
    var icon: String { get }          // SF Symbol name
    /// Small views either side of the closed notch (the space grows to fit, up to 190pt).
    func leading() -> AnyView
    func trailing() -> AnyView
    /// The panel shown when the notch is open (about 580 x 108pt).
    func panel() -> AnyView
    /// Optional: a data source to credit in the panel's top bar.
    var credit: (text: String, url: URL)? { get }
    /// Optional: called once when the app starts, for timers or downloads.
    func start()
}

extension NotchModule {
    var credit: (text: String, url: URL)? { nil }
    func start() {}
}

let allModules: [NotchModule] = [
    ClockModule(),
]
