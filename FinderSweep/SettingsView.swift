import SwiftUI

@MainActor
struct SettingsView: View {
    @ObservedObject var monitor: SweepMonitor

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
                    settingLabel("Monitoring")

                    VStack(alignment: .leading, spacing: 6) {
                        Picker("Monitoring", selection: $monitor.mode) {
                            Text("Per window").tag(SweepMode.perWindow)
                            Text("All windows").tag(SweepMode.allWindows)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        Text(modeDescription)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                GridRow(alignment: .top) {
                    settingLabel(intervalLabel)

                    Picker(intervalLabel, selection: $monitor.interval) {
                        ForEach(SweepInterval.allCases) { interval in
                            Text("\(interval.rawValue) min").tag(interval)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            }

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

    private var modeDescription: String {
        switch monitor.mode {
        case .perWindow: "Each Finder window closes on its own timer."
        case .allWindows: "A shared timer closes all open Finder windows together."
        }
    }

    private var intervalLabel: String {
        monitor.mode == .perWindow ? "Close after" : "Close every"
    }

    private func settingLabel(_ title: String) -> some View {
        Text(title)
            .font(.body.weight(.medium))
            .padding(.top, 4)
            .accessibilityHidden(true)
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
