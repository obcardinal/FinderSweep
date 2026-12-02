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
    @State private var sweepFeedback: ManualSweepResult?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !monitor.hasAccessibilityPermission { permissionPrompt }

            settingsGroup {
                HStack {
                    sectionHeading("Automatic closing", symbol: "timer")
                    Spacer()
                    automaticClosingToggle
                }
                Divider()
                automaticClosingOptions
            }

            settingsGroup {
                HStack(spacing: 12) {
                    sectionHeading("Manual closing", symbol: "hand.tap")
                    Spacer()
                    sweepButton
                }
                Divider()
                shortcutControls
                if let sweepFeedback { helpText(feedbackMessage(for: sweepFeedback)) }
            }

            settingsGroup {
                sectionHeading("Startup & menu bar", symbol: "menubar.rectangle")
                Divider()
                systemOptions
            }

            if monitor.hasAccessibilityPermission {
                Label("Accessibility access granted", systemImage: "checkmark.shield")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
        }
        .padding(18)
        .frame(width: 520, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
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
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled, sweepFeedbackID == feedbackID {
                sweepFeedback = nil
                sweepFeedbackID = nil
            }
        }
    }

    private func settingsGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(.primary.opacity(0.10), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }

    private func sectionHeading(_ title: LocalizedStringKey, symbol: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(Color.accentColor)
                .frame(width: 19)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
        }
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
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
            GridRow {
                settingLabel(Text("Timer mode"))

                CapsulePicker(
                    title: "Timer mode",
                    options: SweepMode.allCases,
                    selection: $monitor.mode,
                    label: { $0 == .perWindow ? "Per window" : "All windows" }
                )
            }

            GridRow {
                settingLabel(Text(monitor.mode == .perWindow ? "Close after" : "Close every"))

                CapsulePicker(
                    title: "Closing interval",
                    options: SweepInterval.allCases,
                    selection: $monitor.interval,
                    label: { "\($0.rawValue) min" }
                )
            }

            GridRow {
                Color.clear
                    .gridCellUnsizedAxes([.horizontal, .vertical])
                    .accessibilityHidden(true)
                helpText(timerExplanation)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var timerExplanation: String {
        if monitor.isPaused {
            return "Timers are paused. You can still close windows manually."
        }
        switch monitor.mode {
        case .perWindow: return "Each Finder window has its own countdown."
        case .allWindows: return "One countdown closes all open Finder windows together."
        }
    }

    private func settingLabel(_ label: Text) -> some View {
        label.frame(minWidth: 80, alignment: .leading)
            .accessibilityHidden(true)
    }

    private var sweepButton: some View {
        Button {
            monitor.closeAllNow { result in
                sweepFeedback = result
                sweepFeedbackID = UUID()
            }
        } label: {
            HStack(spacing: 5) {
                Group {
                    if case .requested = sweepFeedback {
                        Image(systemName: "checkmark").fontWeight(.semibold)
                    } else {
                        Image("SweepBroom")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                    }
                }
                .frame(width: 15, height: 15)
                Text("Close All Finder Windows")
            }
            .padding(.horizontal, 3)
        }
        .modifier(SettingsCapsuleStyle())
        .accessibilityLabel("Close All Finder Windows")
        .help("Close every open Finder window now")
    }

    private func feedbackMessage(for result: ManualSweepResult) -> String {
        switch result {
        case .noWindows:
            return "No Finder windows are open."
        case .requested(let count), .partiallyRequested(let count):
            let message = count == 1
                ? "Sent a close request for one window."
                : "Sent close requests for \(count) windows."
            if case .partiallyRequested = result { return message + " Some windows may still be open." }
            return message
        case .failed:
            return monitor.hasAccessibilityPermission
                ? "Finder couldn’t complete the request. Try again."
                : "Grant Accessibility access to close Finder windows."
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
                    .modifier(SettingsCapsuleStyle())
                    .accessibilityLabel("Global shortcut")
                    .accessibilityValue(globalShortcut.shortcut?.spokenText ?? "Off")
                    .help("Change global shortcut")

                    shortcutActions
                } else {
                    Text(pendingShortcut?.displayText ?? "Press a shortcut…")
                        .foregroundStyle(.secondary)

                    Button("Cancel", action: stopRecordingShortcut)
                        .modifier(SettingsCapsuleStyle())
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
                            .modifier(SettingsCapsuleStyle())
                            .controlSize(.small)
                            .fixedSize()
                    }
                }
            }

            startupToggle("Show Settings at launch", isOn: Binding(
                get: { !startup.hideMainWindowAtLaunch },
                set: { startup.hideMainWindowAtLaunch = !$0 }
            ))
            startupToggle("Show menu bar icon", isOn: Binding(
                get: { !startup.hideMenuBarIcon },
                set: { startup.hideMenuBarIcon = !$0 }
            ))

            if startup.hideMenuBarIcon {
                helpText("To reopen Settings, open FinderSweep from Applications.")
            }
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

    private var permissionPrompt: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("Accessibility access required").font(.headline)
                helpText("Allow FinderSweep to close Finder windows.")
            }
            .accessibilityElement(children: .combine)

            Spacer()
            grantAccessButton
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private var grantAccessButton: some View {
        Button("Grant Access", action: monitor.requestAccessibilityPermission)
            .modifier(SettingsCapsuleStyle(prominent: true))
    }
}

private struct SettingsCapsuleStyle: ViewModifier {
    var prominent = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                content.buttonStyle(.glassProminent).buttonBorderShape(.capsule)
            } else {
                content.buttonStyle(.glass).buttonBorderShape(.capsule)
            }
        } else if prominent {
            content.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        } else {
            content.buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }
}

private struct CapsulePicker<Option: Hashable>: View {
    let title: String
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    @FocusState private var hasFocus: Bool

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                Button {
                    select(option)
                } label: {
                    Text(label(option))
                        .font(.system(size: 12, weight: selection == option ? .semibold : .regular))
                        .foregroundStyle(selection == option ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 23)
                        .background {
                            if selection == option { Capsule().fill(Color.accentColor) }
                        }
                        .overlay {
                            if hasFocus && selection == option {
                                Capsule().inset(by: 2).stroke(.white, lineWidth: 1.5)
                                    .allowsHitTesting(false)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityAddTraits(selection == option ? .isSelected : [])
            }
        }
        .padding(3)
        .fixedSize()
        .background(.primary.opacity(0.065), in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(.primary.opacity(0.12), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .focusable()
        .focused($hasFocus)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { step(by: -1) }
        .onKeyPress(.rightArrow) { step(by: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(title))
    }

    private func select(_ option: Option) {
        Task { @MainActor in selection = option }
    }

    private func step(by offset: Int) -> KeyPress.Result {
        guard let index = options.firstIndex(of: selection) else { return .ignored }
        let next = index + offset
        if options.indices.contains(next) { select(options[next]) }
        return .handled
    }
}
