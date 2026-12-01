import Combine
import Foundation
import ServiceManagement

@MainActor
final class StartupPreferences: ObservableObject {
    private enum Key {
        static let hideMainWindowAtLaunch = "startup.hideMainWindowAtLaunch"
        static let hideMenuBarIcon = "startup.hideMenuBarIcon"
        static let openAtLogin = "startup.openAtLogin"
    }

    @Published var hideMainWindowAtLaunch: Bool {
        didSet { defaults.set(hideMainWindowAtLaunch, forKey: Key.hideMainWindowAtLaunch) }
    }

    @Published var hideMenuBarIcon: Bool {
        didSet { defaults.set(hideMenuBarIcon, forKey: Key.hideMenuBarIcon) }
    }

    @Published private(set) var openAtLogin = true
    @Published private(set) var loginItemMessage: String?
    @Published private(set) var needsLoginItemApproval = false

    private let defaults: UserDefaults
    private let loginItem = SMAppService.mainApp
    private var failedLoginItemSetting: Bool?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hideMainWindowAtLaunch = defaults.object(forKey: Key.hideMainWindowAtLaunch) as? Bool ?? true
        hideMenuBarIcon = defaults.bool(forKey: Key.hideMenuBarIcon)
    }

    func prepareAtLaunch() {
        // Only apply the default once so later changes in System Settings take precedence.
        if defaults.object(forKey: Key.openAtLogin) == nil {
            setOpenAtLogin(true)
        } else {
            refreshLoginItemStatus()
        }
    }

    func refreshLoginItemStatus() {
        let status = loginItem.status
        let registered = Self.isRegistered(status)

        openAtLogin = registered
        needsLoginItemApproval = status == .requiresApproval

        if failedLoginItemSetting == registered {
            failedLoginItemSetting = nil
        }

        if let failedLoginItemSetting {
            loginItemMessage = failedLoginItemSetting
                ? "FinderSweep could not enable Open at Login. Turn it on again to retry."
                : "FinderSweep could not disable Open at Login. Turn it off again to retry."
        } else if needsLoginItemApproval {
            loginItemMessage = "To allow FinderSweep to open at login, enable it in System Settings."
        } else {
            loginItemMessage = nil
        }
    }

    func setOpenAtLogin(_ enabled: Bool) {
        defaults.set(enabled, forKey: Key.openAtLogin)
        failedLoginItemSetting = nil

        if enabled != Self.isRegistered(loginItem.status) {
            do {
                if enabled {
                    try loginItem.register()
                } else {
                    try loginItem.unregister()
                }
            } catch {
                failedLoginItemSetting = enabled
            }
        }

        refreshLoginItemStatus()
    }

    func openLoginItemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private static func isRegistered(_ status: SMAppService.Status) -> Bool {
        // A registered but unapproved item stays selectable so it can also be removed in the app.
        status == .enabled || status == .requiresApproval
    }
}
