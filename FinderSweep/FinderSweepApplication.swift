import AppKit
import Combine
import SwiftUI

@main
enum FinderSweepApplication {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let monitor = SweepMonitor()
    private let startup = StartupPreferences()
    private let globalShortcut = GlobalShortcut()
    private let menu = NSMenu()
    private var statusItem: NSStatusItem?
    private var statusVisibility: AnyCancellable?
    private var pauseItem: NSMenuItem?
    private var settingsWindow: NSWindow?
    private var settingsWindowTopLeft: NSPoint?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        configureMenu()
        configureStatusItem()
        startup.prepareAtLaunch()
        monitor.start()
        globalShortcut.start { [weak self] in
            self?.monitor.closeAllNow()
        }

        if !startup.hideMainWindowAtLaunch {
            showSettings()
        }

        monitor.requestAccessibilityPermission()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        startup.refreshLoginItemStatus()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        monitor.requestAccessibilityPermission()
        return false
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = settingsWindow, notification.object as? NSWindow === window else { return }
        settingsWindowTopLeft = NSPoint(x: window.frame.minX, y: window.frame.maxY)
        settingsWindow = nil
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = item.button else { return }

        button.image = NSImage(named: "StatusIcon")
        button.imagePosition = .imageOnly
        button.toolTip = "FinderSweep · Click to close Finder windows. Right-click for options."
        button.setAccessibilityLabel("FinderSweep")
        button.setAccessibilityHelp("Closes Finder windows. Right-click for more options.")
        button.target = self
        button.action = #selector(handleStatusClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
        statusVisibility = startup.$hideMenuBarIcon.sink { [weak item] hidden in
            item?.isVisible = !hidden
        }
    }

    private func configureMenu() {
        let pause = makeItem("Pause", action: #selector(togglePause))
        #if compiler(>=6.4)
        if #available(macOS 27.0, *) {
            pause.preferredImageVisibility = .visible
        }
        #endif
        pauseItem = pause
        menu.addItem(pause)
        menu.addItem(.separator())
        menu.addItem(makeItem("About FinderSweep", action: #selector(showAbout)))
        menu.addItem(.separator())
        menu.addItem(makeItem("Settings...", action: #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(makeItem("Quit FinderSweep", action: #selector(quit), key: "q"))
    }

    private func makeItem(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func handleStatusClick(_ button: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isContextClick = event?.type == .rightMouseUp
            || (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true)

        guard isContextClick else {
            monitor.closeAllNow()
            return
        }

        let isPaused = monitor.isPaused
        pauseItem?.title = isPaused ? "Start" : "Pause"
        pauseItem?.image = NSImage(
            systemSymbolName: isPaused ? "play.fill" : "pause.fill",
            accessibilityDescription: nil
        )
        button.highlight(true)
        defer { button.highlight(false) }

        let bounds = button.bounds
        let bottom = button.isFlipped ? bounds.maxY + 4 : bounds.minY - 4
        menu.popUp(positioning: nil, at: NSPoint(x: bounds.minX, y: bottom), in: button)
    }

    @objc private func togglePause() {
        monitor.togglePause()
    }

    @objc private func showAbout() {
        FinderSweepAboutPanel.present()
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let controller = NSHostingController(rootView: SettingsView(
                monitor: monitor,
                startup: startup,
                globalShortcut: globalShortcut
            ))
            let window = NSWindow(contentViewController: controller)
            window.title = "FinderSweep Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.setContentSize(controller.view.fittingSize)
            if let settingsWindowTopLeft {
                window.setFrameTopLeftPoint(settingsWindowTopLeft)
            } else {
                window.center()
            }
            settingsWindow = window
        }

        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
