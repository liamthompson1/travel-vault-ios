import PhotosUI
import SwiftUI

struct HomeView: View {
    @Environment(EventStore.self) private var store
    let onOpenCountdown: (CountdownEvent) -> Void
    @State private var showsWizard = false

    private var homeCountdowns: [CountdownEvent] {
        store.sortedEvents.filter { !$0.isPast() }
    }

    var body: some View {
        NavigationStack {
            Group {
                if homeCountdowns.isEmpty {
                    emptyState
                } else {
                    countdownGrid
                }
            }
            .navigationTitle("Countdowns")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    PinyataToolbarLogo()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showsWizard = true } label: {
                        Label("New countdown", systemImage: "plus")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                }
            }
        }
        .sheet(isPresented: $showsWizard) {
            NewCountdownWizard()
        }
    }

    private var countdownGrid: some View {
        ZStack {
            CountdownGridBackdrop()
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    homePageTitle

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Everything worth looking forward to.")
                            .font(.countdown(.headline, weight: .semibold))
                        Text("\(homeCountdowns.count) \(homeCountdowns.count == 1 ? "countdown" : "countdowns")")
                            .font(.countdown(.subheadline))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        LazyVGrid(
                            columns: [
                                GridItem(.adaptive(minimum: 160, maximum: 280), spacing: 12)
                            ],
                            alignment: .leading,
                            spacing: 12
                        ) {
                            ForEach(homeCountdowns) { event in
                                Button {
                                    onOpenCountdown(event)
                                } label: {
                                    CountdownGridCard(
                                        event: event,
                                        imageData: store.imageData(for: event),
                                        now: context.date
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                }
                // Match the navigation bar's 16pt leading margin so the
                // title, supporting copy and card grid share one vertical axis.
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 110)
            }
            .scrollIndicators(.hidden)
        }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
    }

    private var emptyState: some View {
        ZStack {
            CountdownGridBackdrop()
                .ignoresSafeArea()

            ContentUnavailableView {
                Label("Nothing to count down to", systemImage: "hourglass")
            } description: {
                Text("Create a holiday countdown or add any date that matters.")
            } actions: {
                Button { showsWizard = true } label: {
                    Text("Create countdown")
                        .fullWidthTapTarget()
                }
                .buttonStyle(.glassProminent)
            }
            .padding(.horizontal, 24)

            homePageTitle
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var homePageTitle: some View {
        Text("Countdowns")
            .font(.countdown(.largeTitle, weight: .bold))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("home-page-title")
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CountdownGridBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color(uiColor: .systemGroupedBackground)

                Circle()
                    .fill(Color.cyan.opacity(colorScheme == .dark ? 0.18 : 0.12))
                    .frame(width: 380, height: 380)
                    .blur(radius: 80)
                    .offset(x: 190, y: -300)

                Circle()
                    .fill(Color.indigo.opacity(colorScheme == .dark ? 0.22 : 0.1))
                    .frame(width: 420, height: 420)
                    .blur(radius: 90)
                    .offset(x: -210, y: 330)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
    }
}

private struct CountdownGridCard: View {
    let event: CountdownEvent
    let imageData: Data?
    let now: Date

    private var days: Int { event.daysRemaining(at: now) }

    var body: some View {
        ZStack {
            CountdownGridCardBackdrop(event: event, imageData: imageData)

            LinearGradient(
                colors: [.black.opacity(0.08), .black.opacity(0.22), .black.opacity(0.78)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 9) {
                    Image(systemName: event.category.systemImage)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(.black.opacity(0.18), in: .circle)

                    Text(event.category.title.uppercased())
                        .font(.countdown(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)

                    Spacer(minLength: 0)

                    if event.isFeatured {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .accessibilityLabel("Main countdown")
                    }
                }

                Text(event.title)
                    .font(.countdown(.title3, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .minimumScaleFactor(0.78)
                    .allowsTightening(true)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(2)
                    .shadow(color: .black.opacity(0.28), radius: 5, y: 2)

                Text(event.nextTargetDate(at: now).formatted(
                    date: .abbreviated,
                    time: event.includesTime ? .shortened : .omitted
                ))
                .font(.countdown(.caption))
                .foregroundStyle(.white.opacity(0.74))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .layoutPriority(1)

                Spacer(minLength: 4)

                countdownStatus

                Divider()
                    .overlay(.white.opacity(0.18))

                HStack(spacing: 6) {
                    Text("View countdown")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                }
                .font(.countdown(.caption, weight: .bold))
                .foregroundStyle(.white)
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 280, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .glassEffect(.clear.interactive(), in: .rect(cornerRadius: 24))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.title), \(accessibilityStatus), View countdown")
        .accessibilityHint("Opens countdown details")
        .accessibilityIdentifier("countdown-card-\(event.id.uuidString)")
    }

    @ViewBuilder
    private var countdownStatus: some View {
        if days < 0 {
            Text("Passed")
                .font(.countdown(.title2, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
        } else if days == 0 {
            Text("Today")
                .font(.countdown(.title2, weight: .bold))
                .foregroundStyle(.white)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(days)")
                    .font(.countdown(size: 42, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                Text(days == 1 ? "day to go" : "days to go")
                    .font(.countdown(.caption, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.74))
                    .lineLimit(2)
            }
            .foregroundStyle(.white)
        }
    }

    private var accessibilityStatus: String {
        if days < 0 { return "passed" }
        if days == 0 { return "today" }
        return "\(days) \(days == 1 ? "day" : "days") to go"
    }
}

private struct CountdownGridCardBackdrop: View {
    let event: CountdownEvent
    let imageData: Data?

    var body: some View {
        GeometryReader { proxy in
            Group {
                if let imageData, let image = UIImage(data: imageData) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: event.theme.colors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
    }
}

struct CountdownExperienceView: View {
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let eventID: UUID
    let showsEditButton: Bool
    let showsBackdrop: Bool
    @State private var editingEvent: CountdownEvent?
    @State private var sharingEvent: CountdownEvent?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photoErrorMessage: String?

    init(
        eventID: UUID,
        showsEditButton: Bool = true,
        showsBackdrop: Bool = true
    ) {
        self.eventID = eventID
        self.showsEditButton = showsEditButton
        self.showsBackdrop = showsBackdrop
    }

    var body: some View {
        Group {
            if let event = store.event(id: eventID) {
                eventContent(event)
            } else {
                ContentUnavailableView(
                    "Countdown not found",
                    systemImage: "calendar.badge.exclamationmark"
                )
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .sheet(item: $editingEvent) { event in
            EventEditorView(event: event, existingImageData: store.imageData(for: event))
        }
        .sheet(item: $sharingEvent) { event in
            SharePreviewView(event: event, imageData: store.imageData(for: event))
        }
        .task(id: selectedPhoto) {
            guard let selectedPhoto else { return }
            defer { self.selectedPhoto = nil }

            do {
                guard let data = try await selectedPhoto.loadTransferable(type: Data.self),
                      let event = store.event(id: eventID) else {
                    photoErrorMessage = "That photo couldn’t be loaded. Please choose another one."
                    return
                }
                try store.save(event, newImageData: data)
            } catch {
                photoErrorMessage = error.localizedDescription
            }
        }
        .alert("Couldn’t add photo", isPresented: Binding(
            get: { photoErrorMessage != nil },
            set: { if !$0 { photoErrorMessage = nil } }
        )) {
            Button("OK") { photoErrorMessage = nil }
        } message: {
            Text(photoErrorMessage ?? "Please try again.")
        }
        .onChange(of: store.events) { _, events in
            guard !events.contains(where: { $0.id == eventID }) else { return }
            editingEvent = nil
            dismiss()
        }
    }

    private func eventContent(_ event: CountdownEvent) -> some View {
        GeometryReader { geometry in
            // Liquid Glass renders a soft halo outside its layout bounds.
            // Keep extra inset so the visible glass never touches or crosses the screen edge.
            let contentWidth = min(max(geometry.size.width - 64, 0), 430)
            let shareBottomInset: CGFloat = geometry.size.height < 700 ? 44 : 50
            let imageData = store.imageData(for: event)
            let needsPhoto = imageData == nil

            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    VStack(spacing: geometry.size.height < 700 ? 16 : 22) {
                        Text(event.title)
                            .font(.countdown(
                                size: geometry.size.height < 700 ? 34 : 40,
                                weight: .bold
                            ))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(4)
                            .minimumScaleFactor(0.62)

                        CountdownPanel(event: event)
                    }
                    .frame(width: contentWidth)
                    .frame(maxHeight: .infinity, alignment: .center)
                    .layoutPriority(1)

                    VStack(spacing: 10) {
                        EventMetadataFooter(
                            event: event,
                            dateText: compactDateText(for: event)
                        )

                        if !event.note.isEmpty {
                            Text(event.note)
                                .font(.countdown(.caption))
                                .foregroundStyle(.white.opacity(0.58))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                                .padding(.horizontal, 12)
                        }

                        if let travel = event.travelDetails {
                            CompactTravelDetails(details: travel)
                        }
                    }
                    .frame(width: contentWidth)
                    .padding(.bottom, shareBottomInset + (needsPhoto ? 168 : 110))
                }

                VStack(spacing: 10) {
                    if needsPhoto {
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            Label("Add a photo", systemImage: "photo.badge.plus")
                                .font(.countdown(.body, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.glass)
                        .contentShape(Rectangle())
                        .accessibilityIdentifier("countdown-add-photo-button")
                    }

                    Button { sharingEvent = event } label: {
                        Label("Share countdown", systemImage: "square.and.arrow.up")
                            .font(.countdown(.headline, weight: .bold))
                            .fullWidthTapTarget(minHeight: 48)
                    }
                    .buttonStyle(.glassProminent)
                    .contentShape(Rectangle())
                    .accessibilityLabel("Share")
                    .accessibilityIdentifier("countdown-share-button")
                }
                .frame(width: contentWidth)
                .padding(.bottom, shareBottomInset)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background {
            if showsBackdrop {
                EventBackdrop(event: event, imageData: store.imageData(for: event))
                    .ignoresSafeArea()
            }
        }
        .toolbar {
            if showsEditButton {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editingEvent = event } label: {
                        Image(systemName: "pencil")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Edit")
                }
            }
        }
    }

    private func compactDateText(for event: CountdownEvent) -> String {
        let start = event.nextTargetDate()
        var value = start.formatted(.dateTime.day().month(.abbreviated).year())

        if let end = event.nextEndDate() {
            value += " – \(end.formatted(.dateTime.day().month(.abbreviated).year()))"
        }

        if event.includesTime {
            value += " · \(start.formatted(date: .omitted, time: .shortened))"
        }

        return value
    }
}

private struct EventMetadataFooter: View {
    let event: CountdownEvent
    let dateText: String

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: event.category.systemImage)
                Text(event.category.title)

                if event.repeatsYearly {
                    Text("·")
                    Image(systemName: "arrow.trianglehead.2.clockwise")
                    Text("Yearly")
                }
            }

            Text(dateText)
                .multilineTextAlignment(.center)
        }
        .font(.countdown(.caption, weight: .medium))
        .foregroundStyle(.white.opacity(0.58))
    }
}

private struct CountdownPanel: View {
    let event: CountdownEvent

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let targetDate = event.nextTargetDate(at: context.date)

            if targetDate <= context.date,
               !Calendar.current.isDate(targetDate, inSameDayAs: context.date) {
                CountdownMessageTile(
                    title: "Hope it was brilliant",
                    systemImage: "sparkles"
                )
            } else if targetDate <= context.date {
                CountdownMessageTile(
                    title: "It’s time!",
                    systemImage: "party.popper.fill"
                )
            } else {
                let countdown = event.countdown(at: context.date)
                CountdownUnitRow(units: countdownUnits(for: countdown))
            }
        }
    }

    private func countdownUnits(for countdown: CountdownComponents) -> [CountdownDisplayUnit] {
        [
            CountdownDisplayUnit(
                id: "days",
                value: countdown.days,
                label: countdown.days == 1 ? "day" : "days"
            ),
            CountdownDisplayUnit(
                id: "hours",
                value: countdown.hours,
                label: countdown.hours == 1 ? "hr" : "hrs"
            ),
            CountdownDisplayUnit(
                id: "minutes",
                value: countdown.minutes,
                label: countdown.minutes == 1 ? "min" : "mins"
            ),
            CountdownDisplayUnit(
                id: "seconds",
                value: countdown.seconds,
                label: countdown.seconds == 1 ? "sec" : "secs"
            )
        ]
    }
}

private struct CountdownDisplayUnit: Identifiable {
    let id: String
    let value: Int
    let label: String
}

private struct CountdownUnitRow: View {
    let units: [CountdownDisplayUnit]

    var body: some View {
        GeometryReader { geometry in
            let spacing: CGFloat = 8
            let unitWidth = max(
                0,
                (geometry.size.width - spacing * CGFloat(units.count - 1))
                    / CGFloat(units.count)
            )

            HStack(spacing: spacing) {
                ForEach(units) { unit in
                    CountdownUnit(
                        value: unit.value,
                        label: unit.label,
                        width: unitWidth
                    )
                    .accessibilityIdentifier("countdown-unit-\(unit.id)")
                }
            }
            .frame(width: geometry.size.width, alignment: .leading)
            .clipped()
        }
        .frame(height: 88)
    }
}

private struct CountdownUnit: View {
    let value: Int
    let label: String
    let width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 1) {
            Text("\(value)")
                .font(.countdown(size: 30, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .animation(
                    reduceMotion ? nil : .snappy(duration: 0.3),
                    value: value
                )
                .lineLimit(1)
                .minimumScaleFactor(0.65)

            Text(label.uppercased())
                .font(.countdown(size: 10, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(.white.opacity(0.65))
        }
        .foregroundStyle(.white)
        .frame(width: width, height: 88)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(label)")
    }
}

private struct CountdownMessageTile: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.countdown(.title2, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}

private struct CompactTravelDetails: View {
    let details: TravelDetails

    private var flightSummary: String? {
        let airline = details.airline.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = details.flightNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let flight = number.isEmpty ? airline : number

        if !flight.isEmpty, let route = details.routeText {
            return "\(flight) · \(route)"
        }
        if !flight.isEmpty { return flight }
        return details.routeText
    }

    var body: some View {
        let stay = details.destinationText

        if flightSummary != nil || stay != nil {
            VStack(spacing: 0) {
                if let flightSummary {
                    CompactTravelRow(systemImage: "airplane", value: flightSummary)
                }

                if flightSummary != nil, stay != nil {
                    Divider()
                        .overlay(.white.opacity(0.12))
                        .padding(.leading, 34)
                }

                if let stay {
                    CompactTravelRow(systemImage: "bed.double.fill", value: stay)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .glassEffect(.clear, in: .rect(cornerRadius: 20))
            .clipped()
        }
    }
}

private struct CompactTravelRow: View {
    let systemImage: String
    let value: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .frame(width: 20)
                .foregroundStyle(.white.opacity(0.65))

            Text(value)
                .font(.countdown(.caption, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
    }
}
