import SwiftUI
import AppKit

final class NotchState: ObservableObject {
    @Published var isOpen = false
    @Published var editing = false        // keeps the notch open while typing
    @Published var tab = 0
    @Published var notch = CGSize(width: 185, height: 32)
    /// Space beside the closed notch, sized to fit what the module shows there.
    @Published var leading: CGFloat = 62
    @Published var trailing: CGFloat = 62
    static let open = CGSize(width: 620, height: 172)
    static func wing(_ content: CGFloat) -> CGFloat { min(max(content + 24, 40), 190) }
    var outline: NotchOutline {
        NotchOutline(progress: isOpen ? 1 : 0, notch: notch, leading: leading, trailing: trailing)
    }
}

/// The black shape, from closed (progress 0) to open (progress 1).
/// Flat at the top so it merges with the bezel, rounded at the bottom.
struct NotchOutline: Shape {
    var progress: CGFloat
    var notch: CGSize, leading: CGFloat, trailing: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue; FrameTrace.mark(newValue) }
    }
    func rect(in r: CGRect) -> CGRect {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * progress }
        let left = mix(r.midX - notch.width / 2 - leading, r.minX)
        let right = mix(r.midX + notch.width / 2 + trailing, r.maxX)
        return CGRect(x: left, y: r.minY, width: right - left, height: mix(notch.height, r.height))
    }
    func path(in r: CGRect) -> Path {
        let radius = 10 + 18 * min(max(progress, 0), 1)
        return UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
            .path(in: rect(in: r))
    }
}

/// Fades and scales content from the same progress as the outline, so the
/// two can never drift apart, even when the pointer leaves halfway through.
struct Reveal: ViewModifier, Animatable {
    var progress: CGFloat
    let from: CGFloat, to: CGFloat      // hidden at `from`, fully shown at `to`
    var scale: CGFloat = 1              // size when hidden
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    func body(content: Content) -> some View {
        let t = min(max((progress - from) / (to - from), 0), 1)
        let eased = t * t * (3 - 2 * t)
        content.scaleEffect(scale + (1 - scale) * eased, anchor: .top).opacity(eased)
    }
}

struct NotchView: View {
    @EnvironmentObject var state: NotchState
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var module: NotchModule { allModules[state.tab] }

    var body: some View {
        // Both layers always exist at their final size. Opening only moves the
        // outline and fades between them, so nothing is built or laid out mid-motion.
        let p: CGFloat = state.isOpen ? 1 : 0
        ZStack(alignment: .top) {
            Color.black
            closed.modifier(Reveal(progress: p, from: 0.3, to: 0))
                .allowsHitTesting(!state.isOpen).accessibilityHidden(state.isOpen)
            opened.modifier(Reveal(progress: p, from: 0.25, to: 0.9, scale: 0.92))
                .allowsHitTesting(state.isOpen).accessibilityHidden(!state.isOpen)
        }
        .frame(width: NotchState.open.width, height: NotchState.open.height)
        .clipShape(state.outline)
        // No bounce: the open panel fills its window, so overshoot would be cut off.
        // A spring keeps its speed if it is reversed partway.
        .animation(reduceMotion ? nil : .spring(duration: state.isOpen ? 0.42 : 0.36, bounce: 0), value: state.isOpen)
        .environment(\.colorScheme, .dark)
    }

    private var closed: some View {
        HStack(spacing: 0) {
            module.leading().fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { state.leading = NotchState.wing($0) }
                .frame(width: state.leading)
            Color.clear.frame(width: state.notch.width)
            module.trailing().fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { state.trailing = NotchState.wing($0) }
                .frame(width: state.trailing)
        }
        .frame(height: state.notch.height)
        .offset(x: (state.trailing - state.leading) / 2)   // keep the gap over the notch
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
                if let c = module.credit {
                    Link(c.text, destination: c.url).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                        .padding(.trailing, 10)
                }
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
        allModules.forEach { $0.start() }
        // React as the pointer moves; the timer covers the delay before closing.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] _ in self?.track() }) { monitors.append(m) }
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
        let f = panel.frame
        let shape = state.outline.rect(in: CGRect(origin: .zero, size: f.size))
        let hot = NSRect(x: f.minX + shape.minX, y: f.maxY - shape.height, width: shape.width, height: shape.height + 2)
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
