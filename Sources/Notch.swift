import SwiftUI
import AppKit

final class NotchState: ObservableObject {
    @Published var isOpen = false
    @Published var editing = false        // keeps the notch open while typing
    @Published var tab = 0
    @Published var notch = CGSize(width: 185, height: 32)
    static let wing: CGFloat = 62
    static let open = CGSize(width: 620, height: 172)
    var closed: CGSize { CGSize(width: notch.width + Self.wing * 2, height: notch.height) }
    var size: CGSize { isOpen ? Self.open : closed }
}

/// Flat at the top so it merges with the bezel, rounded at the bottom.
struct NotchShape: Shape {
    var radius: CGFloat
    var animatableData: CGFloat { get { radius } set { radius = newValue } }
    func path(in r: CGRect) -> Path {
        UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous).path(in: r)
    }
}

struct NotchView: View {
    @EnvironmentObject var state: NotchState
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var module: NotchModule { allModules[state.tab] }

    var body: some View {
        // Only the black shape changes size. The content sits still at its final
        // position, pinned to the top, and is uncovered as the shape grows.
        NotchShape(radius: state.isOpen ? 28 : 10).fill(.black)
            .frame(width: state.size.width, height: state.size.height)
            .overlay(alignment: .top) {
                ZStack(alignment: .top) {
                    if state.isOpen { opened.transition(fade(inAfter: 0.10)) }
                    else { closed.transition(fade(inAfter: 0.20)) }
                }.fixedSize()
            }
            .clipShape(NotchShape(radius: state.isOpen ? 28 : 10))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // No bounce: the open panel fills its window, so overshoot would be cut off.
            .animation(reduceMotion ? nil : .smooth(duration: state.isOpen ? 0.38 : 0.30), value: state.isOpen)
        .environment(\.colorScheme, .dark)
    }

    /// Old content leaves quickly, new content arrives once there is room for it.
    private func fade(inAfter delay: Double) -> AnyTransition {
        if reduceMotion { return .identity }
        return .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.18).delay(delay)),
                           removal: .opacity.animation(.easeOut(duration: 0.08)))
    }

    private var closed: some View {
        HStack(spacing: 0) {
            module.leading().frame(width: NotchState.wing)
            Spacer(minLength: state.notch.width)
            module.trailing().frame(width: NotchState.wing)
        }.frame(width: state.closed.width, height: state.notch.height)
    }

    private var opened: some View {
        VStack(spacing: 12) {
            HStack {
                if allModules.count > 1 {
                    ForEach(allModules.indices, id: \.self) { i in
                        Button { state.editing = false; state.tab = i } label: {
                            Image(systemName: allModules[i].icon).foregroundStyle(.white.opacity(i == state.tab ? 1 : 0.45))
                                .frame(width: 26, height: 24).contentShape(Rectangle())
                        }.buttonStyle(.plain).help(allModules[i].title)
                    }
                } else {
                    Text(module.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                LoginSwitch()
                Button { NSApp.terminate(nil) } label: {
                    Image(systemName: "power").foregroundStyle(.white.opacity(0.5)).frame(width: 26, height: 24).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Quit")
            }
            .font(.system(size: 12)).frame(height: state.notch.height)
            module.panel()
        }
        .padding(.horizontal, 20).frame(width: NotchState.open.width, height: NotchState.open.height, alignment: .top)
    }
}

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    // AppKit normally pushes windows below the menu bar; the notch must not move.
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }
}

final class FirstClickHost<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let state = NotchState()
    let keepOpen = CommandLine.arguments.contains("--open")
    var panel: NotchPanel!
    var timer: Timer?
    var leftAt: Date?
    var monitors: [Any] = []

    func applicationDidFinishLaunching(_ n: Notification) {
        panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let host = FirstClickHost(rootView: NotchView().environmentObject(state))
        host.sizingOptions = []
        host.safeAreaRegions = []
        panel.contentView = host
        place()
        panel.orderFrontRegardless()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.place() }

        if let i = CommandLine.arguments.firstIndex(of: "--uitest") {
            return runUITest(self, saveTo: CommandLine.arguments[i + 1])
        }
        let t = Timer(timeInterval: 0.07, repeats: true) { [weak self] _ in self?.track() }
        t.tolerance = 0.03
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { [weak self] _ in self?.close() }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] e in
            guard e.keyCode == 53, let s = self?.state else { return e }   // Esc
            if s.editing { s.editing = false } else { self?.close() }
            return nil
        }) { monitors.append(m) }
    }

    func place() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        if let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            state.notch = CGSize(width: r.minX - l.maxX, height: screen.safeAreaInsets.top)
        }
        let s = NotchState.open, f = screen.frame
        panel.setFrame(NSRect(x: f.midX - s.width / 2, y: f.maxY - s.height, width: s.width, height: s.height), display: true)
    }

    /// The window is always full size, but clicks pass through unless the
    /// pointer is over the part that is drawn.
    func track(at p: NSPoint = NSEvent.mouseLocation) {
        let f = panel.frame, s = state.size
        let hot = NSRect(x: f.midX - s.width / 2, y: f.maxY - s.height, width: s.width, height: s.height + 2)
        let inside = hot.contains(p)
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        if inside || keepOpen {
            leftAt = nil
            if !state.isOpen { state.isOpen = true }
        } else if state.isOpen && !state.editing && NSEvent.pressedMouseButtons == 0 {
            if leftAt == nil { leftAt = Date() }
            if Date().timeIntervalSince(leftAt!) > 0.25 { close() }
        }
    }

    func close() {
        guard !keepOpen, state.isOpen else { return }
        state.editing = false
        state.isOpen = false
        leftAt = nil
        panel.resignKey()
    }
}
