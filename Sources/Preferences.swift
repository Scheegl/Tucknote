import AppKit
import ServiceManagement
import SwiftUI

enum Appearance: String, CaseIterable {
    case system = "System", light = "Light", dark = "Dark"

    var native: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

@MainActor
final class Preferences: ObservableObject {
    @Published var showCount = UserDefaults.standard.object(forKey: "showCount") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(showCount, forKey: "showCount")
            onChange?()
        }
    }
    @Published var appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: "appearance")
            onChange?()
        }
    }
    @Published private(set) var shortcut = CaptureShortcut(rawValue: UserDefaults.standard.integer(forKey: "captureShortcut")) ?? .controlOption
    @Published var hotkeyAvailable = true
    @Published var shortcutError: String?

    func saveShortcut(_ value: CaptureShortcut) {
        shortcut = value
        UserDefaults.standard.set(value.rawValue, forKey: "captureShortcut")
    }
    @Published private(set) var loginStatus = SMAppService.Status.notRegistered
    @Published private(set) var loginError: String?
    var onChange: (() -> Void)?

    func refreshLogin() {
        loginStatus = SMAppService.mainApp.status
    }

    func setLogin(_ enabled: Bool) {
        loginError = nil
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = error.localizedDescription
        }
        refreshLogin()
    }
}

struct PreferencesView: View {
    @ObservedObject var preferences: Preferences
    let openAbout: () -> Void
    let changeShortcut: (CaptureShortcut) -> Void
    let showCaptureGuide: () -> Void
    @AppStorage(Inbox.automaticTitlesKey) private var automaticTitles = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                BrandMark()
                Text("Settings").font(.system(.title2, design: .rounded, weight: .semibold))
            }
            HStack {
                Text("Appearance")
                Spacer()
                TucknoteChoices(choices: Appearance.allCases, selection: $preferences.appearance) { $0.rawValue }
                    .accessibilityLabel("Appearance")
            }
            Toggle("Open at login", isOn: Binding(
                get: { preferences.loginStatus == .enabled || preferences.loginStatus == .requiresApproval },
                set: { preferences.setLogin($0) }
            ))
            if preferences.loginStatus == .requiresApproval {
                Button("Approve in System Settings") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let error = preferences.loginError {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Show inbox count in menu bar", isOn: $preferences.showCount)
            Toggle("Fetch titles from other sites automatically", isOn: $automaticTitles)
                .help("Reads titles and short descriptions from public HTTPS pages.")
            Divider()
            Picker("Capture Shortcut", selection: Binding(get: { preferences.shortcut }, set: changeShortcut)) {
                ForEach(CaptureShortcut.allCases) { shortcut in
                    Text(shortcut.label).tag(shortcut)
                }
            }
            .pickerStyle(.menu)
            .buttonStyle(.borderless)
            if let error = preferences.shortcutError {
                Text(error).font(.callout).foregroundStyle(.secondary)
            }
            Text("Press the shortcut while dragging a link to show the drop target.")
                .fixedSize(horizontal: false, vertical: true)
                .font(.callout).foregroundStyle(.secondary)
            Text("Select with Up or Down. Return edits. Command + Shift + A archives.")
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("Capture Guide", action: showCaptureGuide)
                Spacer()
                Button("About Tucknote…", action: openAbout)
            }
        }
        .padding(22).frame(width: 420, alignment: .leading)
        .modifier(TucknoteSurface())
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            preferences.refreshLogin()
        }
    }
}
