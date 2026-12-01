import AppKit
import Carbon
import SwiftUI

@MainActor
struct SettingsView: View {
    @ObservedObject var monitor: SweepMonitor
    @ObservedObject var startup: StartupPreferences
    @ObservedObject var globalShortcut: GlobalShortcut

    @State private var recordingWindowNumber: Int?
    @State private var shortcutEventMonitor: Any?
    @State private var pendingShortcut: Shortcut?
    @State private var recordingMessage: String?
    @State private var sweepFeedbackID: UUID?

    private let closeAfter = "Close after"
    private let closeEvery = "Close every"
    private let sectionHeadingSpacing: CGFloat = 22

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: sectionHeadingSpacing) {
                sectionHeading("System")
                systemOptions
            }

            Divider()

            VStack(alignment: .leading, spacing: sectionHeadingSpacing) {
                sectionHeading("Automatic closing")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .trailing) {
                        automaticClosingToggle
                    }

                automaticClosingOptions
            }

            Divider()

            VStack(alignment: .leading, spacing: sectionHeadingSpacing) {
                sectionHeading("Manual closing")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .trailing) {
                        sweepButton
                    }

                shortcutControls
            }
        }
        .padding(24)
        .frame(width: 520, alignment: .leading)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            stopRecordingShortcut()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
            if let window = notification.object as? NSWindow, isRecordingWindow(window) {
                stopRecordingShortcut()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
            if let window = notification.object as? NSWindow, isRecordingWindow(window) {
                stopRecordingShortcut()
            }
        }
        .onDisappear(perform: stopRecordingShortcut)
        .task(id: sweepFeedbackID) {
            guard let feedbackID = sweepFeedbackID else { return }
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled, sweepFeedbackID == feedbackID {
                sweepFeedbackID = nil
            }
        }
    }

    private func sectionHeading(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.system(size: 15, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private var automaticClosingToggle: some View {
        Toggle("Automatic closing", isOn: Binding(
            get: { !monitor.isPaused },
            set: { isEnabled in
                let shouldPause = !isEnabled
                if monitor.isPaused != shouldPause {
                    monitor.togglePause()
                }
            }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .accessibilityLabel("Automatic closing")
    }

    private var automaticClosingOptions: some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 14) {
            GridRow(alignment: .top) {
                settingLabel(Text("Monitoring"))

                VStack(alignment: .leading, spacing: 6) {
                    Picker("Monitoring", selection: $monitor.mode) {
                        Text("Per window").tag(SweepMode.perWindow)
                        Text("All windows").tag(SweepMode.allWindows)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    stableMonitoringText(
                        perWindow: "Each Finder window closes on its own timer.",
                        allWindows: "A shared timer closes all open Finder windows together."
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }

            GridRow(alignment: .top) {
                settingLabel(stableMonitoringText(perWindow: closeAfter, allWindows: closeEvery))

                Picker("Closing interval", selection: $monitor.interval) {
                    ForEach(SweepInterval.allCases) { interval in
                        Text("\(interval.rawValue) min").tag(interval)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 330, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private var sweepButton: some View {
        let button = Button {
            sweepFeedbackID = UUID()
            monitor.closeAllNow()
        } label: {
            Group {
                if sweepFeedbackID == nil {
                    Image("SweepBroom")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .semibold))
                }
            }
            .frame(width: 20, height: 20)
            .frame(width: 28, height: 28)
        }
        .buttonBorderShape(.circle)
        .accessibilityLabel("Close All Finder Windows")
        .help("Close all Finder windows")

        if #available(macOS 26.0, *) {
            button.buttonStyle(.glass)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    private var shortcutControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Global shortcut")
                    .accessibilityHidden(true)

                Spacer()

                if recordingWindowNumber == nil {
                    Button(action: startRecordingShortcut) {
                        Text(globalShortcut.shortcut?.displayText ?? "Set Shortcut…")
                            .fontWeight(.medium)
                    }
                    .accessibilityLabel("Global shortcut")
                    .accessibilityValue(globalShortcut.shortcut?.displayText ?? "Off")
                    .help("Change global shortcut")

                    shortcutActions
                } else {
                    Text(pendingShortcut?.displayText ?? "Press a shortcut…")
                        .foregroundStyle(.secondary)

                    Button("Cancel", action: stopRecordingShortcut)
                        .accessibilityLabel("Cancel Shortcut Recording")
                }
            }

            if recordingWindowNumber != nil {
                helpText(recordingMessage ?? "Use Command, Option, or Control with another key. Press Escape to cancel.")
            } else if let error = globalShortcut.errorMessage {
                helpText(error)
            }
        }
    }

    private var shortcutActions: some View {
        Menu {
            Button("Reset to Default") {
                globalShortcut.setShortcut(.defaultValue)
            }
            .disabled(globalShortcut.shortcut == .defaultValue && globalShortcut.errorMessage == nil)

            Button("Disable Shortcut") {
                globalShortcut.setShortcut(nil)
            }
            .disabled(globalShortcut.shortcut == nil)
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Shortcut Actions")
    }

    private func startRecordingShortcut() {
        guard recordingWindowNumber == nil,
              let window = NSApp.windows.first(where: {
                  $0.isVisible && $0.contentViewController is NSHostingController<SettingsView>
              })
        else { return }

        let windowNumber = window.windowNumber
        recordingWindowNumber = windowNumber
        recordingMessage = nil
        globalShortcut.beginRecording()
        shortcutEventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .keyUp, .leftMouseUp, .rightMouseUp, .otherMouseUp]
        ) { event in
            switch event.type {
            case .keyDown, .keyUp:
                guard (event.window ?? NSApp.keyWindow)?.windowNumber == windowNumber else { return event }
                return handleShortcutEvent(event)
            default:
                Task { @MainActor in
                    if recordingWindowNumber == windowNumber { stopRecordingShortcut() }
                }
                return event
            }
        }
        if shortcutEventMonitor == nil { stopRecordingShortcut() }
    }

    private func isRecordingWindow(_ window: NSWindow) -> Bool {
        window.windowNumber == recordingWindowNumber
    }

    private func handleShortcutEvent(_ event: NSEvent) -> NSEvent? {
        if event.type == .keyUp {
            guard let pendingShortcut, event.keyCode == pendingShortcut.keyCode else { return event }
            self.pendingShortcut = nil
            if globalShortcut.setShortcut(pendingShortcut) {
                stopRecordingShortcut()
            } else {
                recordingMessage = globalShortcut.errorMessage
            }
            return nil
        }

        if event.keyCode == UInt16(kVK_Escape) {
            stopRecordingShortcut()
            return nil
        }
        guard !event.isARepeat, pendingShortcut == nil else { return nil }
        guard let shortcut = Shortcut(event: event) else {
            // Let keyboard navigation leave the recorder just like a pointer click.
            if event.keyCode == UInt16(kVK_Tab) {
                stopRecordingShortcut()
                return event
            }
            recordingMessage = "Use Command, Option, or Control with another key."
            return nil
        }

        // Register on key release so the recording keystroke cannot trigger the action.
        pendingShortcut = shortcut
        recordingMessage = nil
        return nil
    }

    private func stopRecordingShortcut() {
        guard recordingWindowNumber != nil else { return }
        recordingWindowNumber = nil
        if let shortcutEventMonitor {
            NSEvent.removeMonitor(shortcutEventMonitor)
            self.shortcutEventMonitor = nil
        }
        pendingShortcut = nil
        globalShortcut.endRecording()
    }

    private func stableMonitoringText(perWindow: String, allWindows: String) -> some View {
        let isPerWindow = monitor.mode == .perWindow
        // Both strings contribute to layout so changing modes leaves the grid in place.
        return ZStack(alignment: .topLeading) {
            Text(perWindow)
                .opacity(isPerWindow ? 1 : 0)
                .accessibilityHidden(!isPerWindow)
            Text(allWindows)
                .opacity(isPerWindow ? 0 : 1)
                .accessibilityHidden(isPerWindow)
        }
    }

    private func settingLabel(_ label: some View) -> some View {
        label
            .frame(width: 70, alignment: .leading)
            .padding(.top, 4)
            .accessibilityHidden(true)
    }

    private var systemOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            startupToggle("Open at Login", isOn: Binding(
                get: { startup.openAtLogin },
                set: { startup.setOpenAtLogin($0) }
            ))

            if let message = startup.loginItemMessage {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    helpText(message)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if startup.needsLoginItemApproval {
                        Button("System Settings", action: startup.openLoginItemSettings)
                            .controlSize(.small)
                            .fixedSize()
                    }
                }
            }

            startupToggle("Hide main window at launch", isOn: $startup.hideMainWindowAtLaunch)
            startupToggle("Hide menu bar icon", isOn: $startup.hideMenuBarIcon)

            if startup.hideMenuBarIcon {
                helpText("Open FinderSweep again from Finder to show Settings.")
            }

            accessibilityStatus
                .padding(.top, 6)
        }
        .toggleStyle(.switch)
    }

    private func startupToggle(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityLabel(Text(title))
    }

    private func helpText(_ message: String) -> some View {
        Text(message)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var accessibilityStatus: some View {
        HStack(spacing: 10) {
            Image(systemName: monitor.hasAccessibilityPermission ? "checkmark.shield" : "exclamationmark.shield")
                .font(.system(size: 18))
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("Accessibility")
                    .font(.body.weight(.medium))

                Text(monitor.hasAccessibilityPermission
                     ? "FinderSweep can close Finder windows."
                     : "Allow FinderSweep to close Finder windows.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            Spacer()

            if !monitor.hasAccessibilityPermission {
                grantAccessButton
            }
        }
    }

    @ViewBuilder
    private var grantAccessButton: some View {
        let button = Button("Grant Access", action: monitor.requestAccessibilityPermission)
        if #available(macOS 26.0, *) {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.borderedProminent)
        }
    }
}
