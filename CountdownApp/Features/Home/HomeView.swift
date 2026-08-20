import PhotosUI
import SwiftUI

struct HomeView: View {
    @Environment(EventStore.self) private var store
    @Environment(WidgetInstallationMonitor.self) private var widgetInstallation
    @AppStorage("widgetPromotionHasBeenPresented") private var widgetPromotionHasBeenPresented = false
    let onOpenCountdown: (CountdownEvent) -> Void
    @State private var showsCreateMenu = false
    @State private var pendingCreationRoute: PinyataCreationRoute?
    @State private var activeCreationRoute: PinyataCreationRoute?
    @State private var showsWidgetPromotion = false
    @State private var eventIDsBeforeWizard = Set<UUID>()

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
                    Button { presentCreation(source: "toolbar") } label: {
                        Label("New countdown", systemImage: "plus")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                }
            }
        }
        .sheet(isPresented: $showsCreateMenu, onDismiss: launchSelectedCreationRoute) {
            PinyataCreateMenu { route in
                pendingCreationRoute = route
            }
        }
        .sheet(item: $activeCreationRoute, onDismiss: handleCreationDismissal) { route in
            switch route {
            case .quickCreate:
                PinyataMagicCreateView(purpose: .quickCreate)
            case .bookingImport:
                PinyataMagicCreateView(purpose: .bookingImport)
            case .manual:
                NewCountdownWizard()
            }
        }
        .sheet(isPresented: $showsWidgetPromotion) {
            if let event = widgetPromotionEvent {
                WidgetPromotionSheet(event: event)
            }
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

                    if shouldShowWidgetPromotion {
                        WidgetPromotionCard {
                            widgetPromotionHasBeenPresented = true
                            showsWidgetPromotion = true
                        }
                    }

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
                                    CountdownAnalytics.trackClick(
                                        "home_countdown_opened",
                                        value: event.category.rawValue
                                    )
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

                            Button {
                                presentCreation(source: "ghost-card")
                            } label: {
                                CreateCountdownGridCard()
                            }
                            .buttonStyle(.plain)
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
            .trackCountdownScroll(screen: "home")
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
                Button { presentCreation(source: "empty-state") } label: {
                    Text("Create countdown")
                        .fullWidthTapTarget()
                }
                .buttonStyle(.glassProminent)
                .tint(.pinyataPurple)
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

    private var widgetPromotionEvent: CountdownEvent? {
        if let id = store.recentlyCreatedEventID,
           let event = store.event(id: id),
           !event.isPast() {
            return event
        }
        return store.primaryEvent ?? homeCountdowns.first
    }

    private var shouldShowWidgetPromotion: Bool {
        widgetInstallation.hasChecked
            && !widgetInstallation.hasHomeScreenWidget
            && widgetPromotionEvent != nil
    }

    private func handleCreationDismissal() {
        Task { @MainActor in
            await widgetInstallation.refresh()
            let currentEventIDs = Set(store.events.map(\.id))
            let createdCountdown = !currentEventIDs
                .subtracting(eventIDsBeforeWizard)
                .isEmpty

            if !createdCountdown {
                CountdownAnalytics.trackPage(.home)
            }

            guard createdCountdown,
                  !widgetPromotionHasBeenPresented,
                  !widgetInstallation.hasHomeScreenWidget else { return }

            widgetPromotionHasBeenPresented = true
            showsWidgetPromotion = true
        }
    }

    private func presentCreation(source: String) {
        CountdownAnalytics.trackClick(
            "new_countdown_opened",
            value: source
        )
        eventIDsBeforeWizard = Set(store.events.map(\.id))
        pendingCreationRoute = nil
        switch PinyataMagicService.shared.availability {
        case .available:
            CountdownAnalytics.trackAutomatic(
                "pinyata_magic_availability",
                value: "available"
            )
            showsCreateMenu = true
        case .unavailable(let reason):
            CountdownAnalytics.trackAutomatic(
                "pinyata_creation_menu_skipped",
                value: "apple-intelligence-unavailable"
            )
            CountdownAnalytics.trackCapture(
                "pinyata_magic_unavailable_reason",
                value: reason
            )
            activeCreationRoute = .manual
        }
    }

    private func launchSelectedCreationRoute() {
        guard let route = pendingCreationRoute else { return }
        pendingCreationRoute = nil
        Task { @MainActor in
            await Task.yield()
            activeCreationRoute = route
        }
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

private struct CreateCountdownGridCard: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .frame(width: 56, height: 56)
                .background(Color.primary.opacity(0.07), in: .circle)

            VStack(spacing: 6) {
                Text("New countdown")
                    .font(.countdown(.headline, weight: .bold))

                Text("Add something to look forward to")
                    .font(.countdown(.caption))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
        }
        .foregroundStyle(.primary)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(height: 280)
        .background(Color.primary.opacity(0.025), in: .rect(cornerRadius: 24))
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .glassEffect(.clear.interactive(), in: .rect(cornerRadius: 24))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("New countdown")
        .accessibilityHint("Creates a new countdown")
        .accessibilityIdentifier("create-countdown-card")
    }
}

private struct CountdownGridCard: View {
    let event: CountdownEvent
    let imageData: Data?
    let now: Date

    private var days: Int { event.daysRemaining(at: now) }
    private var lifecycleState: CountdownLifecycleState {
        event.lifecycleState(at: now)
    }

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
        switch lifecycleState {
        case .onHoliday:
            Label("On holiday now", systemImage: "sun.horizon.fill")
                .font(.countdown(.title3, weight: .bold))
                .foregroundStyle(.white)
        case .welcomeHome:
            Label("Welcome home", systemImage: "house.fill")
                .font(.countdown(.title3, weight: .bold))
                .foregroundStyle(.white)
        case .happening:
            Label("It’s time!", systemImage: "party.popper.fill")
                .font(.countdown(.title3, weight: .bold))
                .foregroundStyle(.white)
        case .completed:
            Text("Passed")
                .font(.countdown(.title2, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
        case .upcoming:
            if days == 0 {
                Text("Today")
                    .font(.countdown(.title2, weight: .bold))
                    .foregroundStyle(.white)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        daysNumber(fixedWidth: true)
                        daysToGoLabel
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        daysNumber(fixedWidth: false)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        daysToGoLabel
                    }
                }
                .foregroundStyle(.white)
            }
        }
    }

    private func daysNumber(fixedWidth: Bool) -> some View {
        Text("\(days)")
            .font(.countdown(size: 42, weight: .bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(fixedWidth ? 1 : 0.58)
            .allowsTightening(true)
            .fixedSize(horizontal: fixedWidth, vertical: false)
            .contentTransition(.numericText(countsDown: true))
    }

    private var daysToGoLabel: some View {
        Text(days == 1 ? "day to go" : "days to go")
            .font(.countdown(.caption, weight: .semibold))
            .foregroundStyle(.white.opacity(0.74))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private var accessibilityStatus: String {
        switch lifecycleState {
        case .onHoliday: return "On holiday now"
        case .welcomeHome: return "Welcome home"
        case .happening: return "It’s time"
        case .completed: return "passed"
        case .upcoming:
            if days == 0 { return "today" }
            return "\(days) \(days == 1 ? "day" : "days") to go"
        }
    }
}

private struct CountdownGridCardBackdrop: View {
    let event: CountdownEvent
    let imageData: Data?

    var body: some View {
        GeometryReader { proxy in
            Group {
                if let imageData, let image = UIImage(data: imageData) {
                    CroppedEventImage(
                        image: image,
                        crop: event.countdownImageCrop ?? .centered
                    )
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
    @Environment(CountdownCelebrationController.self) private var celebrationController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage("holidayExtrasAccountEmail") private var savedHolidayExtrasEmail = ""
    let eventID: UUID
    let showsEditButton: Bool
    let showsBackdrop: Bool
    let isActive: Bool
    let analyticsScreen: CountdownAnalytics.Screen
    @State private var editingEvent: CountdownEvent?
    @State private var sharingEvent: CountdownEvent?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photoCropRequest: PhotoCropRequest?
    @State private var photoErrorMessage: String?
    @State private var holidayExtrasConnectionEvent: CountdownEvent?
    @State private var isOpeningHolidayExtras = false
    @State private var holidayExtrasErrorMessage: String?
    @State private var didForceCelebration = false
    @State private var birthdaySmashEvent: CountdownEvent?

    init(
        eventID: UUID,
        showsEditButton: Bool = true,
        showsBackdrop: Bool = true,
        isActive: Bool = true,
        analyticsScreen: CountdownAnalytics.Screen = .countdown
    ) {
        self.eventID = eventID
        self.showsEditButton = showsEditButton
        self.showsBackdrop = showsBackdrop
        self.isActive = isActive
        self.analyticsScreen = analyticsScreen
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
        .onChange(of: editingEvent) { oldValue, newValue in
            if oldValue != nil, newValue == nil {
                CountdownAnalytics.trackPage(analyticsScreen)
            }
        }
        .sheet(item: $sharingEvent) { event in
            SharePreviewView(event: event, imageData: store.imageData(for: event))
        }
        .onChange(of: sharingEvent) { oldValue, newValue in
            if oldValue != nil, newValue == nil {
                CountdownAnalytics.trackPage(analyticsScreen)
            }
        }
        .fullScreenCover(item: $birthdaySmashEvent) { event in
            BirthdayPinyataSmashView(
                event: event,
                imageData: store.imageData(for: event)
            ) {
                birthdaySmashEvent = nil
            }
        }
        .sheet(item: $holidayExtrasConnectionEvent) { event in
            let purpose = event.holidayExtrasTripID == nil
                ? HolidayExtrasAccountPurpose.linkTrip
                : .openTrip

            HolidayExtrasAccountConnectionSheet(
                event: event,
                purpose: purpose
            ) { email, idToken in
                if event.holidayExtrasTripID == nil {
                    await CountdownAnalytics.identifyHolidayExtrasUser(
                        email: email,
                        idToken: idToken
                    )
                    let tripID: String
                    do {
                        tripID = try await HolidayExtrasAccountService.shared.createTrip(
                            for: event,
                            idToken: idToken
                        )
                    } catch {
                        CountdownAnalytics.trackError(
                            code: "trip-create-failed",
                            component: "holiday-extras",
                            supplier: "traveller-api"
                        )
                        throw error
                    }
                    var linkedEvent = event
                    linkedEvent.holidayExtrasTripID = tripID
                    linkedEvent.holidayExtrasAccountEmail = email
                    linkedEvent.holidayExtrasLinkedAt = .now
                    try store.save(linkedEvent)
                    CountdownAnalytics.trackHolidayExtrasLinked(
                        email: email,
                        tripID: tripID
                    )
                } else {
                    await openHolidayExtrasTrip(event, idToken: idToken)
                }
            }
        }
        .onChange(of: holidayExtrasConnectionEvent) { oldValue, newValue in
            if oldValue != nil, newValue == nil {
                CountdownAnalytics.trackPage(analyticsScreen)
            }
        }
        .fullScreenCover(item: $photoCropRequest) { request in
            PhotoCropFlow(
                imageData: request.imageData,
                title: request.title,
                initialCountdownCrop: request.initialCountdownCrop,
                initialWidgetCrop: request.initialWidgetCrop
            ) { countdownCrop, widgetCrop in
                guard var event = store.event(id: eventID) else { return }
                event.countdownImageCrop = countdownCrop
                event.widgetImageCrop = widgetCrop

                do {
                    try store.save(event, newImageData: request.imageData)
                    CountdownAnalytics.trackAutomatic(
                        "photo_crop_saved",
                        value: "countdown"
                    )
                    photoCropRequest = nil
                } catch {
                    CountdownAnalytics.trackError(
                        code: "photo-save-failed",
                        component: "photo"
                    )
                    photoErrorMessage = error.localizedDescription
                }
            }
        }
        .onChange(of: photoCropRequest) { oldValue, newValue in
            if oldValue != nil, newValue == nil {
                CountdownAnalytics.trackPage(analyticsScreen)
            }
        }
        .task(id: selectedPhoto) {
            guard let selectedPhoto else { return }
            defer { self.selectedPhoto = nil }

            guard let data = try? await selectedPhoto.loadTransferable(type: Data.self),
                  UIImage(data: data) != nil,
                  let event = store.event(id: eventID) else {
                CountdownAnalytics.trackError(
                    code: "photo-load-failed",
                    component: "photo"
                )
                photoErrorMessage = "That photo couldn’t be loaded. Please choose another one."
                return
            }

            CountdownAnalytics.trackAutomatic(
                "photo_loaded",
                value: "countdown"
            )
            photoCropRequest = PhotoCropRequest(
                imageData: data,
                title: event.title,
                initialCountdownCrop: .centered,
                initialWidgetCrop: .centered,
                replacesImage: true
            )
        }
        .alert("Couldn’t add photo", isPresented: Binding(
            get: { photoErrorMessage != nil },
            set: { if !$0 { photoErrorMessage = nil } }
        )) {
            Button("OK") {
                CountdownAnalytics.trackClick(
                    "photo_error_acknowledged"
                )
                photoErrorMessage = nil
            }
        } message: {
            Text(photoErrorMessage ?? "Please try again.")
        }
        .alert("Couldn’t open Holiday Extras", isPresented: Binding(
            get: { holidayExtrasErrorMessage != nil },
            set: { if !$0 { holidayExtrasErrorMessage = nil } }
        )) {
            Button("OK") {
                CountdownAnalytics.trackClick(
                    "holiday_extras_error_acknowledged"
                )
                holidayExtrasErrorMessage = nil
            }
        } message: {
            Text(holidayExtrasErrorMessage ?? "Please try again.")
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
            let actionButtonCount = 1
                + (event.category == .holiday ? 1 : 0)
                + (needsPhoto ? 1 : 0)
            let actionContentClearance = CountdownActionButtonMetrics
                .contentClearance(buttonCount: actionButtonCount)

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
                            .accessibilityIdentifier("countdown-event-title")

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
                    .padding(
                        .bottom,
                        shareBottomInset + actionContentClearance
                    )
                }

                VStack(spacing: CountdownActionButtonMetrics.spacing) {
                    if event.category == .holiday {
                        HolidayExtrasTripActionButton(
                            isLinked: event.holidayExtrasTripID != nil,
                            isWorking: isOpeningHolidayExtras
                        ) {
                            handleHolidayExtrasAction(for: event)
                        }
                    }

                    if needsPhoto {
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            AddPhotoButtonLabel()
                        }
                        .simultaneousGesture(TapGesture().onEnded {
                            CountdownAnalytics.trackClick(
                                "countdown_photo_picker_opened",
                                value: event.category.rawValue
                            )
                        })
                        .buttonStyle(.glass)
                        .contentShape(Rectangle())
                        .accessibilityLabel("Add a photo")
                        .accessibilityIdentifier("countdown-add-photo-button")
                    }

                    Button {
                        CountdownAnalytics.trackClick(
                            "countdown_share_opened",
                            value: event.category.rawValue
                        )
                        sharingEvent = event
                    } label: {
                        SocialShareButtonLabel()
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.pinyataPurple)
                    .contentShape(Rectangle())
                    .accessibilityLabel("Share")
                    .accessibilityIdentifier("countdown-share-button")
                }
                .frame(width: contentWidth)
                .padding(.bottom, shareBottomInset)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .overlay {
                celebrationMonitor(for: event)
            }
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
                    Button {
                        CountdownAnalytics.trackClick(
                            "countdown_edit_opened",
                            value: event.category.rawValue
                        )
                        editingEvent = event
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

    private func celebrationMonitor(
        for event: CountdownEvent
    ) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Color.clear
                .frame(width: 1, height: 1)
                .onChange(
                    of: event.celebrationTargetDate(at: context.date),
                    initial: true
                ) { _, target in
                    guard target != nil, isActive else { return }
                    if forcesDebugBirthdaySmash {
                        beginForcedBirthdaySmash(for: event)
                        return
                    }
                    beginCelebration(for: event, at: context.date)
                }
                .onChange(of: isActive, initial: true) { _, active in
                    guard active else { return }
                    if forcesDebugBirthdaySmash {
                        beginForcedBirthdaySmash(for: event)
                        return
                    }
                    if forcesDebugCelebration {
                        beginForcedCelebration(for: event)
                        return
                    }
                    beginCelebration(for: event, at: context.date)
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var forcesDebugCelebration: Bool {
#if DEBUG
        ProcessInfo.processInfo.environment[
            "COUNTDOWN_FORCE_CELEBRATION"
        ] == "1"
#else
        false
#endif
    }

    private var forcesDebugBirthdaySmash: Bool {
#if DEBUG
        ProcessInfo.processInfo.environment[
            "COUNTDOWN_UI_TEST_BIRTHDAY_SMASH"
        ] == "1"
#else
        false
#endif
    }

    private func beginForcedBirthdaySmash(for event: CountdownEvent) {
        guard event.category == .birthday, !didForceCelebration else { return }
        didForceCelebration = true
        birthdaySmashEvent = event
    }

    private func beginForcedCelebration(for event: CountdownEvent) {
        guard !didForceCelebration else { return }
        didForceCelebration = true
        presentCelebration(for: event)
    }

    private func beginCelebration(
        for event: CountdownEvent,
        at date: Date
    ) {
        guard store.consumeCelebration(for: event, at: date) else { return }
        CountdownAnalytics.trackAutomatic(
            "countdown_reached_zero",
            value: event.category.rawValue
        )
        if event.category == .birthday {
            CountdownAnalytics.trackAutomatic(
                "pinyata_presented",
                value: "birthday"
            )
            birthdaySmashEvent = event
        } else {
            presentCelebration(for: event)
        }
    }

    private func presentCelebration(for event: CountdownEvent) {
        celebrationController.play(colors: event.theme.colors)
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

    private func handleHolidayExtrasAction(for event: CountdownEvent) {
        CountdownAnalytics.trackClick(
            event.holidayExtrasTripID == nil
                ? "holiday_extras_link_opened"
                : "holiday_extras_trip_opened"
        )
        guard event.holidayExtrasTripID != nil else {
            holidayExtrasConnectionEvent = event
            return
        }

        guard !isOpeningHolidayExtras else { return }
        isOpeningHolidayExtras = true

        Task { @MainActor in
            defer { isOpeningHolidayExtras = false }

            let email = HolidayExtrasAccountService.normalized(
                event.holidayExtrasAccountEmail ?? savedHolidayExtrasEmail
            )
            if !email.isEmpty,
               let idToken = await HolidayExtrasAuthSession.shared.idToken(for: email) {
                await openHolidayExtrasTrip(event, idToken: idToken)
                return
            }

            if event.holidayExtrasAccountEmail != nil {
                holidayExtrasConnectionEvent = event
                return
            }

            await openHolidayExtrasTrip(event, idToken: nil)
        }
    }

    @MainActor
    private func openHolidayExtrasTrip(
        _ event: CountdownEvent,
        idToken: String?
    ) async {
        guard let tripID = event.holidayExtrasTripID else { return }
        CountdownAnalytics.trackHolidayExtrasTripID(tripID)
        let identityEmail = HolidayExtrasAccountService.normalized(
            event.holidayExtrasAccountEmail ?? savedHolidayExtrasEmail
        )
        if !identityEmail.isEmpty {
            CountdownAnalytics.trackHolidayExtrasEmail(identityEmail)
        }

        if let idToken {
            if !identityEmail.isEmpty {
                await CountdownAnalytics.identifyHolidayExtrasUser(
                    email: identityEmail,
                    idToken: idToken
                )
                CountdownAnalytics.trackCustomerState(.authenticated)
            }
            do {
                let authenticatedURL = try await HolidayExtrasAccountService.shared
                    .mobileAppDeepLink(forTripID: tripID, idToken: idToken)
                if await openExternalURL(authenticatedURL) {
                    CountdownAnalytics.trackAutomatic(
                        "holiday_extras_opened",
                        value: "authenticated"
                    )
                    CountdownAnalytics.trackCompletion(.holidayExtrasOpened)
                    return
                }
            } catch {
                CountdownAnalytics.trackError(
                    code: "trip-link-failed",
                    component: "holiday-extras",
                    supplier: "traveller-api"
                )
                // A direct app route still works when the Holiday Extras app
                // already owns the relevant authenticated session.
            }
        }

        if let directURL = HolidayExtrasAppLink.tripURL(id: tripID),
           await openExternalURL(directURL) {
            CountdownAnalytics.trackAutomatic(
                "holiday_extras_opened",
                value: "direct"
            )
            CountdownAnalytics.trackCompletion(.holidayExtrasOpened)
            return
        }

        if await openExternalURL(HolidayExtrasAppLink.appStoreURL) {
            CountdownAnalytics.trackAutomatic(
                "holiday_extras_opened",
                value: "app-store"
            )
            CountdownAnalytics.trackCompletion(.holidayExtrasOpened)
            return
        }

        CountdownAnalytics.trackError(
            code: "app-open-failed",
            component: "holiday-extras"
        )
        holidayExtrasErrorMessage = "Holiday Extras couldn’t be opened. Please try again."
    }

    @MainActor
    private func openExternalURL(_ url: URL) async -> Bool {
        await withCheckedContinuation { continuation in
            openURL(url) { accepted in
                continuation.resume(returning: accepted)
            }
        }
    }
}

private struct SocialShareButtonLabel: View {
    var body: some View {
        HStack(spacing: 12) {
            Text("Share")
                .font(CountdownActionButtonMetrics.labelFont)

            HStack(spacing: 3) {
                destinationLogo("InstagramLogo")
                destinationLogo("FacebookLogo")
                destinationSymbol("message.fill")
            }
            .accessibilityHidden(true)
        }
        .fullWidthTapTarget(minHeight: CountdownActionButtonMetrics.height)
    }

    private func destinationLogo(_ assetName: String) -> some View {
        destinationBadge {
            Image(assetName)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white)
                .frame(width: 12, height: 12)
        }
    }

    private func destinationSymbol(_ systemName: String) -> some View {
        destinationBadge {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .bold))
        }
    }

    private func destinationBadge<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .countdownActionBadge()
    }
}

private struct AddPhotoButtonLabel: View {
    var body: some View {
        HStack(spacing: 12) {
            Text("Add a photo")
                .font(CountdownActionButtonMetrics.labelFont)

            Image(systemName: "photo.badge.plus")
                .font(.system(size: 12, weight: .bold))
                .countdownActionBadge()
                .accessibilityHidden(true)
        }
        .foregroundStyle(.white)
        .fullWidthTapTarget(minHeight: CountdownActionButtonMetrics.height)
    }
}

private extension View {
    func countdownActionBadge() -> some View {
        frame(width: 25, height: 25)
            .background(.white.opacity(0.14), in: .circle)
            .overlay {
                Circle()
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.7)
            }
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
            switch event.lifecycleState(at: context.date) {
            case .upcoming:
                let countdown = event.countdown(at: context.date)
                CountdownUnitRow(units: countdownUnits(for: countdown))
            case .happening:
                CountdownMessageTile(
                    title: "It’s time!",
                    systemImage: "party.popper.fill",
                    accessibilityIdentifier: "countdown-lifecycle-happening"
                )
            case .onHoliday:
                CountdownMessageTile(
                    title: "On holiday now",
                    systemImage: "sun.horizon.fill",
                    accessibilityIdentifier: "countdown-lifecycle-on-holiday"
                )
            case .welcomeHome:
                CountdownMessageTile(
                    title: "Welcome home",
                    systemImage: "house.fill",
                    accessibilityIdentifier: "countdown-lifecycle-welcome-home"
                )
            case .completed:
                CountdownMessageTile(
                    title: "Hope it was brilliant",
                    systemImage: "sparkles",
                    accessibilityIdentifier: "countdown-lifecycle-completed"
                )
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
        .countdownDetailGlass()
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(label)")
    }
}

private struct CountdownMessageTile: View {
    let title: String
    let systemImage: String
    let accessibilityIdentifier: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.countdown(.title2, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .countdownDetailGlass()
            .accessibilityIdentifier(accessibilityIdentifier)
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

                if flightSummary != nil, details.flightsArePredicted == true {
                    Divider()
                        .overlay(.white.opacity(0.12))
                        .padding(.leading, 34)

                    Label(
                        "Predicted flight details — check and update in Edit",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.countdown(.caption2, weight: .bold))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 9)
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
            .countdownDetailGlass()
            .clipped()
            .accessibilityIdentifier("countdown-travel-details")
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

private extension View {
    /// Keeps every information tile on the countdown screen on the same
    /// Liquid Glass material and geometry.
    func countdownDetailGlass() -> some View {
        glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}
