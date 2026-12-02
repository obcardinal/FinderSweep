import AppKit
import ApplicationServices

enum ManualSweepResult: Sendable {
    case noWindows
    case requested(Int)
    case partiallyRequested(Int)
    case failed
}

actor FinderWindowAccess {
    struct WindowID: Hashable, Sendable {
        fileprivate let value: UInt64
    }

    private enum WindowKind {
        case browser(WindowID)
        case other
    }

    private enum ScanResult {
        case complete
        case partial
        case unavailable
    }

    private struct FinderProcess: Equatable {
        let pid: pid_t
        let launchDate: Date?
    }

    private var finder: FinderProcess?
    private var finderElement: AXUIElement?
    private var knownWindows: [AXUIElement: WindowKind] = [:]
    private var nextWindowID: UInt64 = 0

    init() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
    }

    func windowIDs() -> Set<WindowID>? {
        guard updateWindows() == .complete else { return nil }

        return knownWindowIDs
    }

    @discardableResult
    func closeWindows(_ ids: Set<WindowID>) -> Set<WindowID> {
        requestClose(for: ids).retries
    }

    private func requestClose(for ids: Set<WindowID>) -> (accepted: Int, retries: Set<WindowID>) {
        var accepted = 0
        var retries: Set<WindowID> = []
        for (window, kind) in knownWindows {
            guard !Task.isCancelled else { return (accepted, ids) }
            guard case .browser(let id) = kind, ids.contains(id) else { continue }
            let result = pressCloseButton(of: window)
            if result == .success {
                accepted += 1
            } else if result == .cannotComplete || result == .failure {
                retries.insert(id)
            }
        }
        return (accepted, retries)
    }

    func closeAllWindows() -> ManualSweepResult {
        let scan = updateWindows()
        guard scan != .unavailable else { return .failed }
        let ids = knownWindowIDs
        guard !ids.isEmpty else { return scan == .complete ? .noWindows : .failed }

        let accepted = requestClose(for: ids).accepted
        guard accepted > 0 else { return .failed }
        return scan == .complete && accepted == ids.count
            ? .requested(accepted)
            : .partiallyRequested(accepted)
    }

    private var knownWindowIDs: Set<WindowID> {
        Set(knownWindows.values.compactMap { kind in
            guard case .browser(let id) = kind else { return nil }
            return id
        })
    }

    private func updateWindows() -> ScanResult {
        guard !Task.isCancelled else { return .unavailable }

        let application = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")
            .first { !$0.isTerminated }
        let process = application.map {
            FinderProcess(pid: $0.processIdentifier, launchDate: $0.launchDate)
        }
        if finder != process {
            finder = process
            finderElement = process.map { AXUIElementCreateApplication($0.pid) }
            knownWindows.removeAll()
        }
        guard let finderElement else { return .complete }

        var rawWindows: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(finderElement, kAXWindowsAttribute as CFString, &rawWindows)
        guard result == .success, let windows = rawWindows as? [AXUIElement] else {
            // Keep the last identities when Finder temporarily fails to answer.
            return .unavailable
        }

        var updatedWindows: [AXUIElement: WindowKind] = [:]
        var resultForSnapshot = ScanResult.complete
        for window in windows {
            guard !Task.isCancelled else { return .unavailable }
            if let kind = knownWindows[window] ?? identify(window) {
                updatedWindows[window] = kind
            } else {
                resultForSnapshot = .partial
            }
        }
        knownWindows = updatedWindows
        return resultForSnapshot
    }

    private func identify(_ window: AXUIElement) -> WindowKind? {
        var identifier: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, kAXIdentifierAttribute as CFString, &identifier)

        // Finder gives browser windows this identifier, including windows in the Dock.
        switch result {
        case .success:
            guard identifier as? String == "FinderWindow" else { return .other }
            nextWindowID += 1
            return .browser(WindowID(value: nextWindowID))
        case .attributeUnsupported, .noValue, .invalidUIElement:
            return .other
        default:
            return nil
        }
    }

    private func pressCloseButton(of window: AXUIElement) -> AXError {
        var rawButton: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, kAXCloseButtonAttribute as CFString, &rawButton)
        guard result == .success else { return result }
        guard let rawButton, CFGetTypeID(rawButton) == AXUIElementGetTypeID() else { return .noValue }
        guard !Task.isCancelled else { return .cannotComplete }

        return AXUIElementPerformAction(rawButton as! AXUIElement, kAXPressAction as CFString)
    }
}
