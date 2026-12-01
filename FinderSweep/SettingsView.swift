import SwiftUI

@MainActor
struct SettingsView: View {
    @ObservedObject var monitor: SweepMonitor
    @ObservedObject var startup: StartupPreferences

    private let closeAfter = "Close after"
    private let closeEvery = "Close every"

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 12) {
                headingIcon.accessibilityHidden(true)

                Text("Automatic closing")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
            }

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

                    Picker(monitor.mode == .perWindow ? closeAfter : closeEvery, selection: $monitor.interval) {
                        ForEach(SweepInterval.allCases) { interval in
                            Text("\(interval.rawValue) min").tag(interval)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            }

            Divider()

            startupOptions

            Divider()

            accessibilityStatus
        }
        .padding(24)
        .frame(width: 520, alignment: .leading)
    }

    @ViewBuilder
    private var headingIcon: some View {
        let icon = Image(systemName: "macwindow")
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(Color.accentColor)
            .frame(width: 42, height: 42)

        if #available(macOS 26.0, *) {
            icon.glassEffect(.regular, in: .rect(cornerRadius: 12))
        } else {
            icon.background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
        }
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
            .font(.body.weight(.medium))
            .padding(.top, 4)
            .accessibilityHidden(true)
    }

    private var startupOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Startup and visibility")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            startupToggle("Open at Login", isOn: Binding(
                get: { startup.openAtLogin },
                set: { startup.setOpenAtLogin($0) }
            ))

            if let message = startup.loginItemMessage {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    startupHelp(message)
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
                startupHelp("Open FinderSweep again from Finder to show Settings.")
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

    private func startupHelp(_ message: String) -> some View {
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
