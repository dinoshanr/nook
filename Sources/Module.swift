import SwiftUI

/// Everything the notch can show is a module. To add a feature:
/// 1. Make a new file in Sources/Modules with a class that conforms to this.
/// 2. Add it to `allModules` below. A tab for it appears by itself.
protocol NotchModule {
    var id: String { get }
    var title: String { get }
    var icon: String { get }          // SF Symbol name
    /// Small views either side of the closed notch (about 60pt wide each).
    func leading() -> AnyView
    func trailing() -> AnyView
    /// The panel shown when the notch is open (about 580 x 108pt).
    func panel() -> AnyView
}

let allModules: [NotchModule] = [
    ClockModule(),
]
