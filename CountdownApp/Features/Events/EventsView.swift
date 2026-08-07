import SwiftUI

struct CountdownPagerView: View {
    @Environment(EventStore.self) private var store
    let isActive: Bool
    let requestedEventID: UUID?
    @State private var selectedEventID: UUID?
    @State private var showsWizard = false
    @State private var editingEvent: CountdownEvent?

    private var countdowns: [CountdownEvent] {
        store.sortedEvents.filter { !$0.isPast() }
    }

    private var eventIDs: [UUID] { countdowns.map(\.id) }

    var body: some View {
        NavigationStack {
            ZStack {
                if let selectedEvent {
                    EventBackdrop(
                        event: selectedEvent,
                        imageData: store.imageData(for: selectedEvent)
                    )
                    .ignoresSafeArea()
                }

                Group {
                    if countdowns.isEmpty {
                        ContentUnavailableView {
                            Label("No active countdowns", systemImage: "hourglass")
                        } description: {
                            Text("Create something new to start counting down.")
                        } actions: {
                            Button("Create countdown") {
                                CountdownAnalytics.trackClick(
                                    "new_countdown_opened",
                                    value: "countdown-empty-state"
                                )
                                showsWizard = true
                            }
                                .buttonStyle(.glassProminent)
                                .tint(.pinyataPurple)
                        }
                        .padding(.horizontal, 24)
                    } else {
                        TabView(selection: $selectedEventID) {
                            ForEach(countdowns) { event in
                                CountdownExperienceView(
                                    eventID: event.id,
                                    showsEditButton: false,
                                    showsBackdrop: false,
                                    isActive: isActive
                                        && selectedEventID == event.id
                                )
                                    .tag(event.id as UUID?)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .accessibilityIdentifier("countdown-pager")
                        .overlay(alignment: .topLeading) {
                            if countdowns.count > 1 {
                                Text("\(selectedIndex + 1) of \(countdowns.count)")
                                    .font(.countdown(.caption2, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.8))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .glassEffect(.regular, in: .capsule)
                                    .padding(.leading, 16)
                                    .padding(.top, 8)
                                    .accessibilityIdentifier("countdown-page-position")
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Countdown")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    PinyataToolbarLogo()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let selectedEvent {
                        Button {
                            CountdownAnalytics.trackClick(
                                "countdown_edit_opened",
                                value: selectedEvent.category.rawValue
                            )
                            editingEvent = selectedEvent
                        } label: {
                            Image(systemName: "pencil")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                        .accessibilityLabel("Edit")
                    }
                }
            }
        }
        .sheet(isPresented: $showsWizard, onDismiss: {
            CountdownAnalytics.trackPage(.countdown)
        }) {
            NewCountdownWizard()
        }
        .sheet(item: $editingEvent) { event in
            EventEditorView(event: event, existingImageData: store.imageData(for: event))
        }
        .onAppear(perform: synchroniseSelection)
        .onChange(of: eventIDs) { _, _ in synchroniseSelection() }
        .onChange(of: requestedEventID, initial: true) { _, eventID in
            guard let eventID, eventIDs.contains(eventID) else { return }
            selectedEventID = eventID
        }
        .onChange(of: isActive) { _, active in
            guard active else { return }
            synchroniseSelection()
        }
        .onChange(of: store.activeEventID) { _, eventID in
            guard let eventID, eventIDs.contains(eventID) else { return }
            selectedEventID = eventID
        }
        .onChange(of: selectedEventID) { _, eventID in
            guard isActive,
                  let eventID,
                  eventIDs.contains(eventID) else { return }
            store.open(eventID: eventID)
            if let event = store.event(id: eventID) {
                CountdownAnalytics.trackCountdownViewed(event)
            }
        }
    }

    private var selectedIndex: Int {
        guard let selectedEventID,
              let index = eventIDs.firstIndex(of: selectedEventID) else { return 0 }
        return index
    }

    private var selectedEvent: CountdownEvent? {
        guard let selectedEventID else { return nil }
        return store.event(id: selectedEventID)
    }

    private func synchroniseSelection() {
        if let requestedEventID,
           eventIDs.contains(requestedEventID) {
            selectedEventID = requestedEventID
        } else if let activeEventID = store.activeEventID,
           eventIDs.contains(activeEventID) {
            selectedEventID = activeEventID
        } else {
            selectedEventID = eventIDs.first
        }
    }
}

struct PastEventsView: View {
    @Environment(EventStore.self) private var store
    @Binding var path: [UUID]
    @State private var searchText = ""

    private var pastEvents: [CountdownEvent] {
        store.events
            .filter { $0.isPast() }
            .sorted {
                if $0.targetDate == $1.targetDate { return $0.createdAt > $1.createdAt }
                return $0.targetDate > $1.targetDate
            }
    }

    private var filteredEvents: [CountdownEvent] {
        guard !searchText.isEmpty else { return pastEvents }
        return pastEvents.filter {
            $0.title.localizedCaseInsensitiveContains(searchText)
                || $0.category.title.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                CountdownGridBackdrop()
                    .ignoresSafeArea()

                if pastEvents.isEmpty {
                    ContentUnavailableView {
                        Label("No past countdowns", systemImage: "clock.arrow.circlepath")
                    } description: {
                        Text("Finished countdowns will appear here.")
                    }
                    .padding(.horizontal, 24)
                } else {
                    List {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Past")
                                .font(.countdown(.largeTitle, weight: .bold))
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("past-page-title")
                            Text("\(pastEvents.count) finished \(pastEvents.count == 1 ? "countdown" : "countdowns")")
                                .font(.countdown(.subheadline))
                                .foregroundStyle(.secondary)
                        }
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .padding(.vertical, 4)

                        if filteredEvents.isEmpty {
                            ContentUnavailableView.search(text: searchText)
                                .listRowBackground(Color.clear)
                        } else {
                            ForEach(filteredEvents) { event in
                                Button {
                                    path.append(event.id)
                                } label: {
                                    EventRow(event: event)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("past-countdown-row-\(event.id.uuidString)")
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) { store.delete(event) } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .trackCountdownScroll(screen: "past")
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Past")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search past countdowns")
            .navigationDestination(for: UUID.self) { id in
                CountdownExperienceView(
                    eventID: id,
                    analyticsScreen: .past
                )
                .onAppear {
                    guard let event = store.event(id: id) else { return }
                    CountdownAnalytics.trackClick(
                        "past_countdown_opened",
                        value: event.category.rawValue
                    )
                    CountdownAnalytics.trackCountdownViewed(event)
                }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    PinyataToolbarLogo()
                }
            }
        }
        .onChange(of: store.events) { _, events in
            guard let selectedID = path.last,
                  !events.contains(where: { $0.id == selectedID }) else { return }
            path.removeAll()
        }
        .onChange(of: searchText) { oldValue, newValue in
            if oldValue.isEmpty, !newValue.isEmpty {
                CountdownAnalytics.trackClick(
                    "past_search_started"
                )
            } else if !oldValue.isEmpty, newValue.isEmpty {
                CountdownAnalytics.trackClick(
                    "past_search_cleared"
                )
            }
        }
    }
}

private struct EventRow: View {
    let event: CountdownEvent

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: event.theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: event.category.systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(event.title)
                        .font(.countdown(.body, weight: .semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                    if event.isFeatured {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    if event.repeatsYearly {
                        Image(systemName: "arrow.trianglehead.2.clockwise")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(event.nextTargetDate().formatted(date: .abbreviated, time: event.includesTime ? .shortened : .omitted))
                        .font(.countdown(.caption))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Text(event.statusText())
                        .font(.countdown(.caption, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
