import ApplicationServices
import Combine
import Foundation

enum SweepMode: String, CaseIterable, Identifiable {
    case perWindow
    case allWindows

    var id: Self { self }
}

enum SweepInterval: Int, CaseIterable, Identifiable {
    case oneMinute = 1
    case fiveMinutes = 5
    case tenMinutes = 10
    case thirtyMinutes = 30
    case sixtyMinutes = 60

    var id: Int { rawValue }
    fileprivate var duration: Duration { .seconds(rawValue * 60) }
}

@MainActor
final class SweepMonitor: ObservableObject {
    @Published var mode: SweepMode {
        didSet {
            guard mode != oldValue else { return }
            defaults.set(mode.rawValue, forKey: "sweep.mode")
            resetSchedule()
        }
    }

    @Published var interval: SweepInterval {
        didSet {
            guard interval != oldValue else { return }
            defaults.set(interval.rawValue, forKey: "sweep.intervalMinutes")
            resetSchedule()
        }
    }

    @Published private(set) var isPaused: Bool
    @Published private(set) var hasAccessibilityPermission: Bool

    private let defaults: UserDefaults
    private let finder = FinderWindowAccess()
    private var schedule = SweepSchedule()
    private var pausedAt: ContinuousClock.Instant?
    private var pollingTask: Task<Void, Never>?
    private var manualCloseTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.mode = defaults.string(forKey: "sweep.mode").flatMap(SweepMode.init(rawValue:)) ?? .perWindow
        self.interval = SweepInterval(rawValue: defaults.integer(forKey: "sweep.intervalMinutes")) ?? .fiveMinutes

        let isPaused = defaults.bool(forKey: "sweep.paused")
        self.isPaused = isPaused
        self.pausedAt = isPaused ? .now : nil
        self.hasAccessibilityPermission = AXIsProcessTrusted()
    }

    deinit {
        pollingTask?.cancel()
        manualCloseTask?.cancel()
    }

    func start() {
        guard pollingTask == nil else { return }

        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard self != nil else { return }
                await self?.tick()
                do {
                    try await Task.sleep(for: .seconds(1), tolerance: .milliseconds(100))
                } catch {
                    return
                }
            }
        }
    }

    func togglePause() {
        let now = ContinuousClock.now
        if let pausedAt {
            schedule.delay(by: pausedAt.duration(to: now))
            self.pausedAt = nil
            isPaused = false
        } else {
            pausedAt = now
            isPaused = true
        }
        defaults.set(isPaused, forKey: "sweep.paused")
        restartPolling()
    }

    func closeAllNow(completion: ((ManualSweepResult) -> Void)? = nil) {
        guard AXIsProcessTrusted() else {
            requestAccessibilityPermission()
            completion?(.failed)
            return
        }
        guard manualCloseTask == nil else { return }

        manualCloseTask = Task { [weak self, finder] in
            let result = await finder.closeAllWindows()
            self?.manualCloseTask = nil
            if !Task.isCancelled {
                completion?(result)
            }
        }
    }

    func requestAccessibilityPermissionOnFirstLaunch() {
        let key = "accessibility.didRequestAtLaunch"
        guard Bundle.main.bundleIdentifier == "com.obcardinal.FinderSweep",
              !defaults.bool(forKey: key)
        else { return }

        defaults.set(true, forKey: key)
        requestAccessibilityPermission()
    }

    func requestAccessibilityPermission() {
        if AXIsProcessTrusted() {
            updatePermission(true)
            return
        }

        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        updatePermission(AXIsProcessTrustedWithOptions(options))
    }

    private func tick() async {
        updatePermission(AXIsProcessTrusted())
        guard hasAccessibilityPermission, !isPaused, !Task.isCancelled else { return }

        switch mode {
        case .perWindow:
            guard let windows = await finder.windowIDs(), !Task.isCancelled else { return }

            let due = schedule.windowsDue(windows, at: .now, after: interval.duration)
            if !due.isEmpty {
                await finder.closeWindows(due)
            }

        case .allWindows:
            let now = ContinuousClock.now
            if schedule.allWindowsAreDue(at: now, after: interval.duration) {
                if let windows = await finder.windowIDs(), !Task.isCancelled {
                    schedule.pendingSharedWindows.formUnion(windows)
                    schedule.advanceSharedDeadline(at: .now, after: interval.duration)
                }
            }
            if !Task.isCancelled, !schedule.pendingSharedWindows.isEmpty {
                let retries = await finder.closeWindows(schedule.pendingSharedWindows)
                if !Task.isCancelled {
                    schedule.pendingSharedWindows = retries
                }
            }
        }
    }

    private func updatePermission(_ trusted: Bool) {
        guard trusted != hasAccessibilityPermission else { return }

        hasAccessibilityPermission = trusted
        schedule = SweepSchedule()
    }

    private func resetSchedule() {
        schedule = SweepSchedule()
        restartPolling()
    }

    private func restartPolling() {
        guard let pollingTask else { return }

        pollingTask.cancel()
        self.pollingTask = nil
        start()
    }
}

private struct SweepSchedule {
    var pendingSharedWindows: Set<FinderWindowAccess.WindowID> = []

    private var deadlines: [FinderWindowAccess.WindowID: ContinuousClock.Instant] = [:]
    private var sharedDeadline: ContinuousClock.Instant?

    mutating func windowsDue(
        _ windows: Set<FinderWindowAccess.WindowID>,
        at now: ContinuousClock.Instant,
        after interval: Duration
    ) -> Set<FinderWindowAccess.WindowID> {
        deadlines = deadlines.filter { windows.contains($0.key) }
        var due: Set<FinderWindowAccess.WindowID> = []

        for window in windows {
            let deadline = deadlines[window] ?? now.advanced(by: interval)
            deadlines[window] = deadline
            if deadline <= now {
                due.insert(window)
            }
        }
        return due
    }

    mutating func allWindowsAreDue(at now: ContinuousClock.Instant, after interval: Duration) -> Bool {
        guard let sharedDeadline else {
            self.sharedDeadline = now.advanced(by: interval)
            return false
        }

        return sharedDeadline <= now
    }

    mutating func advanceSharedDeadline(at now: ContinuousClock.Instant, after interval: Duration) {
        let next = sharedDeadline?.advanced(by: interval) ?? now
        sharedDeadline = next > now ? next : now.advanced(by: interval)
    }

    mutating func delay(by duration: Duration) {
        deadlines = deadlines.mapValues { $0.advanced(by: duration) }
        sharedDeadline = sharedDeadline?.advanced(by: duration)
    }
}
