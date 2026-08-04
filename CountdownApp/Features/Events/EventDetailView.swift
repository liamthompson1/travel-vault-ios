import SwiftUI

struct EventDetailView: View {
    @Environment(EventStore.self) private var store
    let eventID: UUID
    @State private var showsEditor = false
    @State private var showsShare = false

    var body: some View {
        Group {
            if let event = store.event(id: eventID) {
                ScrollView {
                    VStack(spacing: 20) {
                        EventArtwork(event: event, imageData: store.imageData(for: event))
                        detailContent(event)
                    }
                    .padding(.bottom, 40)
                }
                .trackCountdownScroll(screen: "event-detail")
                .navigationTitle(event.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            CountdownAnalytics.trackClick(
                                "countdown_share_opened",
                                value: event.category.rawValue
                            )
                            showsShare = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Share countdown")
                        Button {
                            CountdownAnalytics.trackClick(
                                "countdown_edit_opened",
                                value: event.category.rawValue
                            )
                            showsEditor = true
                        } label: {
                            Image(systemName: "pencil")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                        .accessibilityLabel("Edit countdown")
                    }
                }
                .sheet(isPresented: $showsEditor) {
                    EventEditorView(event: event, existingImageData: store.imageData(for: event))
                }
                .sheet(isPresented: $showsShare) {
                    SharePreviewView(event: event, imageData: store.imageData(for: event))
                }
                .onAppear {
                    CountdownAnalytics.trackCountdownViewed(event)
                }
            } else {
                ContentUnavailableView("Countdown not found", systemImage: "calendar.badge.exclamationmark")
            }
        }
    }

    private func detailContent(_ event: CountdownEvent) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Label(event.category.title, systemImage: event.category.systemImage)
                Spacer()
                Text(event.statusText())
                    .fontWeight(.semibold)
            }
            .font(.countdown(.subheadline))

            Divider()

            CountdownDetailRow(
                label: "Date",
                value: event.nextTargetDate().formatted(
                    date: .long,
                    time: event.includesTime ? .shortened : .omitted
                )
            )

            if let endDate = event.nextEndDate() {
                CountdownDetailRow(
                    label: "Return",
                    value: endDate.formatted(date: .long, time: .omitted)
                )
            }

            if event.repeatsYearly {
                CountdownDetailRow(label: "Repeats", value: "Every year")
            }

            if let travel = event.travelDetails {
                if let route = travel.routeText {
                    CountdownDetailRow(label: "Route", value: route)
                }
                if let flight = travel.flightText {
                    CountdownDetailRow(label: "Outbound", value: flight)
                }
                if let flight = travel.returnFlightText {
                    CountdownDetailRow(label: "Return flight", value: flight)
                }
                if travel.flightsArePredicted == true,
                   travel.flightText != nil {
                    Label(
                        "Predicted flight details — check and update them in Edit before you travel.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.countdown(.footnote, weight: .semibold))
                    .foregroundStyle(.orange)
                }
                if let destination = travel.destinationText {
                    CountdownDetailRow(label: "Staying", value: destination)
                }
            }

            if !event.note.isEmpty {
                Text(event.note)
                    .font(.countdown(.body))
                    .foregroundStyle(.secondary)
            }

            if let notifications = event.notificationSettings, notifications.isEnabled {
                CountdownDetailRow(label: "Reminders", value: notifications.cadence.title)
            }

            Button {
                CountdownAnalytics.trackClick(
                    "main_countdown_selected",
                    value: event.category.rawValue
                )
                store.setFeatured(event)
            } label: {
                Label(event.isFeatured ? "Main countdown" : "Make main countdown", systemImage: event.isFeatured ? "star.fill" : "star")
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .tint(.pinyataPurple)
            .controlSize(.large)
            .disabled(event.isFeatured)

            Label("Add the Countdown widget from the Home Screen, then long-press it to choose this event.", systemImage: "widget.small")
                .font(.countdown(.footnote))
                .foregroundStyle(.secondary)
        }
        .padding(20)
    }
}

private struct EventArtwork: View {
    let event: CountdownEvent
    let imageData: Data?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            EventBackdrop(event: event, imageData: imageData)
                .frame(height: 330)
                .ignoresSafeArea(.all, edges: [])

            VStack(alignment: .leading, spacing: 4) {
                Text("\(max(0, event.daysRemaining()))")
                    .font(.countdown(size: 70, weight: .bold))
                Text(event.daysRemaining() == 1 ? "DAY TO GO" : "DAYS TO GO")
                    .font(.countdown(.caption, weight: .bold))
                    .tracking(1.4)
            }
            .foregroundStyle(.white)
            .padding(24)
        }
        .frame(height: 330)
        .clipped()
    }
}
