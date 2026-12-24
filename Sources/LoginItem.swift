import SwiftUI
import ServiceManagement

/// Starts Nook when you log in. macOS holds the setting, so it is read back
/// from there: it can also be changed in System Settings > General > Login Items.
final class LoginItem: ObservableObject {
    @Published private(set) var isOn = false
    @Published private(set) var problem: String?

    init() { refresh() }

    func refresh() {
        let status = SMAppService.mainApp.status
        isOn = status == .enabled
        problem = status == .requiresApproval ? "Allow Nook in Login Items" : nil
    }

    func set(_ on: Bool) {
        var failed = false
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            failed = true
            NSLog("Nook login item: \(error)")
        }
        refresh()
        if failed && isOn != on && problem == nil { problem = "Couldn't change this" }
        if on && SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}

struct LoginSwitch: View {
    @StateObject private var login = LoginItem()
    @EnvironmentObject private var notch: NotchState
    var body: some View {
        HStack(spacing: 6) {
            if let p = login.problem { Text(p).foregroundStyle(.orange) }
            Toggle("Open at login", isOn: Binding(get: { login.isOn }, set: { login.set($0) }))
                .toggleStyle(.switch).controlSize(.mini).tint(.orange)
                .foregroundStyle(.white.opacity(0.7))
        }
        .font(.system(size: 11)).lineLimit(1).fixedSize()
        .onChange(of: notch.isOpen) { _, open in if open { login.refresh() } }
    }
}
