import SwiftUI
import WidgetKit

// The app target compiles the real widget view for an exact in-app preview.
// Its entry lives here because the WidgetKit extension owns a separate module.
struct CountdownWidgetEntry: TimelineEntry {
    let date: Date
    let event: CountdownEvent?
}

struct WidgetPromotionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(WidgetInstallationMonitor.self) private var installation

    let event: CountdownEvent

    @State private var showsInstructions = false
    @State private var isChecking = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    if showsInstructions {
                        instructions
                    } else {
                        introduction
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .trackCountdownScroll(screen: "widget-promotion")
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Countdown widget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        CountdownAnalytics.trackClick(
                            "widget_promotion_closed",
                            value: showsInstructions ? "instructions" : "intro"
                        )
                        dismiss()
                    }
                }
            }
        }
        .trackCountdownRageTaps()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            CountdownAnalytics.trackPage(.widget)
            CountdownAnalytics.trackAutomatic(
                "widget_promotion_shown",
                value: installation.hasHomeScreenWidget ? "installed" : "not-installed"
            )
        }
        .onDisappear {
            CountdownAnalytics.trackPage(.home)
        }
    }

    private var introduction: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Text("Keep it on your Home Screen")
                    .font(.countdown(.title, weight: .bold))
                    .multilineTextAlignment(.center)

                Text("See the days, hours and minutes without opening the app.")
                    .font(.countdown(.body))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            widgetPreview

            VStack(spacing: 12) {
                Button {
                    CountdownAnalytics.trackClick("widget_how_to_opened")
                    withAnimation(.snappy) {
                        showsInstructions = true
                    }
                } label: {
                    Label("Show me how", systemImage: "widget.small")
                        .font(.countdown(.headline, weight: .bold))
                        .fullWidthTapTarget()
                }
                .buttonStyle(.glassProminent)
                .tint(.pinyataPurple)
                .accessibilityIdentifier("widget-promotion-show-how")

                Button("Not now") {
                    CountdownAnalytics.trackClick("widget_promotion_dismissed")
                    dismiss()
                }
                .font(.countdown(.body, weight: .semibold))
                .fullWidthTapTarget(minHeight: 44)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("widget-promotion-not-now")
            }
        }
    }

    private var instructions: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Text("Add it in three taps")
                    .font(.countdown(.title, weight: .bold))
                    .multilineTextAlignment(.center)

                Text("You only need to do this once.")
                    .font(.countdown(.body))
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 0) {
                WidgetInstructionRow(
                    number: 1,
                    title: "Touch and hold",
                    detail: "Press an empty area of your Home Screen."
                )
                Divider().padding(.leading, 66)
                WidgetInstructionRow(
                    number: 2,
                    title: "Add a widget",
                    detail: "Tap Edit, then Add Widget."
                )
                Divider().padding(.leading, 66)
                WidgetInstructionRow(
                    number: 3,
                    title: "Find Countdown",
                    detail: "Search Countdown, choose a size and add it."
                )
            }
            .glassEffect(.regular, in: .rect(cornerRadius: 24))

            widgetPreview

            Button {
                Task { await checkForWidget() }
            } label: {
                Group {
                    if isChecking {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Checking…")
                        }
                    } else {
                        Label("I’ve added it", systemImage: "checkmark")
                    }
                }
                .font(.countdown(.headline, weight: .bold))
                .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .tint(.pinyataPurple)
            .disabled(isChecking)
            .accessibilityIdentifier("widget-promotion-complete")
        }
    }

    private var widgetPreview: some View {
        ZStack {
            WidgetBackdrop(event: event)
            CountdownWidgetView(
                entry: CountdownWidgetEntry(date: .now, event: event),
                familyOverride: .systemMedium
            )
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(2.12, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(.white.opacity(0.22), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.16), radius: 20, y: 10)
        .accessibilityRepresentation {
            Text("Preview of the \(event.title) widget")
                .accessibilityIdentifier("widget-promotion-preview")
        }
    }

    @MainActor
    private func checkForWidget() async {
        CountdownAnalytics.trackClick("widget_installation_checked")
        isChecking = true
        await installation.refresh()
        isChecking = false
        CountdownAnalytics.trackAutomatic(
            "widget_installed",
            value: String(installation.hasHomeScreenWidget)
        )
        if installation.hasHomeScreenWidget {
            CountdownAnalytics.trackCompletion(.widgetInstalled)
        }
        dismiss()
    }
}

struct WidgetPromotionCard: View {
    let action: () -> Void

    var body: some View {
        Button {
            CountdownAnalytics.trackClick("widget_promotion_opened")
            action()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "widget.medium")
                    .font(.system(size: 22, weight: .semibold))
                    .frame(width: 48, height: 48)
                    .background(Color.accentColor.opacity(0.14), in: .circle)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Keep it on your Home Screen")
                        .font(.countdown(.subheadline, weight: .bold))
                    Text("Add the Countdown widget")
                        .font(.countdown(.caption))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .padding(16)
            .fullWidthTapTarget(minHeight: 78, alignment: .leading)
        }
        .buttonStyle(.plain)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .glassEffect(.clear.interactive(), in: .rect(cornerRadius: 22))
        .accessibilityLabel("Add the Countdown widget to your Home Screen")
        .accessibilityIdentifier("widget-promotion-card")
    }
}

private struct WidgetInstructionRow: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Text("\(number)")
                .font(.countdown(.headline, weight: .bold))
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.16), in: .circle)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.countdown(.body, weight: .bold))
                Text(detail)
                    .font(.countdown(.subheadline))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(15)
        .accessibilityElement(children: .combine)
    }
}
