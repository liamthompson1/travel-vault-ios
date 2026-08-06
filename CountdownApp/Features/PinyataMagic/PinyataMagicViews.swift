import PhotosUI
import SwiftUI
import Vision

enum PinyataCreationRoute: String, Identifiable {
    case quickCreate
    case bookingImport
    case manual

    var id: String { rawValue }
}

struct PinyataCreateMenu: View {
    let onSelect: (PinyataCreationRoute) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 22) {
            Capsule()
                .fill(.secondary.opacity(0.35))
                .frame(width: 36, height: 5)

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Make a countdown")
                        .font(.countdown(.title2, weight: .bold))
                    Text("Tell Pinyata, start with a screenshot, or build it yourself.")
                        .font(.countdown(.subheadline))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            VStack(spacing: 12) {
                creationButton(
                    title: "Just tell Pinyata",
                    subtitle: "“Mum’s birthday is 14 September”",
                    systemImage: "apple.intelligence",
                    route: .quickCreate,
                    isProminent: true
                )

                creationButton(
                    title: "Start with screenshot",
                    subtitle: "Upload a booking confirmation screenshot",
                    systemImage: "doc.text.viewfinder",
                    route: .bookingImport
                )

                creationButton(
                    title: "Build it myself",
                    subtitle: "Use the full step-by-step flow",
                    systemImage: "slider.horizontal.3",
                    route: .manual
                )
            }

            Label(
                "Powered by Apple Intelligence on this iPhone",
                systemImage: "apple.intelligence"
            )
                .font(.countdown(.caption))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 20)
        .presentationDetents([.height(510)])
        .presentationDragIndicator(.hidden)
        .presentationBackground(.ultraThinMaterial)
        .trackCountdownRageTaps()
        .onAppear {
            CountdownAnalytics.trackPage(.pinyataMagic)
            CountdownAnalytics.trackAutomatic(
                "pinyata_magic_availability",
                value: "available"
            )
        }
    }

    @ViewBuilder
    private func creationButton(
        title: String,
        subtitle: String,
        systemImage: String,
        route: PinyataCreationRoute,
        isProminent: Bool = false
    ) -> some View {
        let button = Button {
            CountdownAnalytics.trackClick(
                "pinyata_creation_route_selected",
                value: route.rawValue
            )
            onSelect(route)
            dismiss()
        } label: {
            HStack(spacing: 15) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 42, height: 42)
                    .background(.primary.opacity(0.08), in: .circle)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.countdown(.body, weight: .bold))
                    Text(subtitle)
                        .font(.countdown(.caption))
                        .foregroundStyle(isProminent ? .white.opacity(0.82) : .secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(
                        isProminent
                            ? Color.white.opacity(0.75)
                            : Color.primary.opacity(0.3)
                    )
            }
            .foregroundStyle(isProminent ? .white : .primary)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 72)
            .contentShape(.rect(cornerRadius: 22))
        }
        if isProminent {
            button
                .buttonStyle(.glassProminent)
                .tint(.pinyataPurple)
                .accessibilityIdentifier("pinyata-route-\(route.rawValue)")
        } else {
            button
                .buttonStyle(.glass)
                .accessibilityIdentifier("pinyata-route-\(route.rawValue)")
        }
    }
}

struct PinyataMagicCreateView: View {
    let purpose: PinyataMagicPurpose

    @Environment(EventStore.self) private var store
    @Environment(CountdownCelebrationController.self) private var celebrationController
    @Environment(\.dismiss) private var dismiss

    @State private var input = ""
    @State private var selectedScreenshot: PhotosPickerItem?
    @State private var draft: PinyataMagicDraft?
    @State private var draftBeforeRevision: PinyataMagicDraft?
    @State private var isWorking = false
    @State private var isRefreshingFlights = false
    @State private var errorMessage: String?
    @State private var flightSelection: PinyataFlightSelection?
    @State private var showsDepartureAirportPicker = false
    @State private var showsTripDateReview = false
    @State private var showsReminderEditor = false
    @State private var skipsFlightLookup = false
    @FocusState private var inputFocused: Bool

    private var isImport: Bool { purpose == .bookingImport }

    var body: some View {
        NavigationStack {
            ZStack {
                CountdownGridBackdrop()
                    .ignoresSafeArea()

                if let draft {
                    proposal(draft)
                } else {
                    inputView
                }
            }
            .navigationTitle(isImport ? "Start with screenshot" : "Pinyata Magic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        handleClose()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(
                        draft == nil && draftBeforeRevision != nil
                            ? "Back to summary"
                            : "Cancel"
                    )
                }
            }
        }
        .interactiveDismissDisabled(isWorking)
        .task(id: selectedScreenshot) {
            guard let selectedScreenshot else { return }
            await readScreenshot(selectedScreenshot)
        }
        .alert("Pinyata needs a hand", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Please try again.")
        }
        .onAppear {
            CountdownAnalytics.trackPage(.pinyataMagic)
            CountdownAnalytics.trackAutomatic(
                "pinyata_magic_opened",
                value: purpose.rawValue
            )
            inputFocused = !isImport
        }
        .trackCountdownRageTaps()
        .sheet(item: $flightSelection) { selection in
            PinyataFlightSelectionView(selection: selection) { selectedDraft in
                flightSelection = nil
                Task { await finishFlightSelection(selectedDraft) }
            }
        }
        .sheet(isPresented: $showsDepartureAirportPicker) {
            PinyataDepartureAirportPicker { airport in
                showsDepartureAirportPicker = false
                Task { await selectDepartureAirport(airport) }
            }
        }
        .sheet(isPresented: $showsTripDateReview) {
            if let draft {
                PinyataTripDateReviewView(draft: draft) { outbound, inbound in
                    showsTripDateReview = false
                    Task {
                        await confirmTripDates(
                            outbound: outbound,
                            inbound: inbound
                        )
                    }
                }
            }
        }
        .sheet(isPresented: $showsReminderEditor) {
            if let draft {
                PinyataReminderEditView(draft: draft) { settings in
                    guard var updatedDraft = self.draft else { return }
                    updatedDraft.notificationSettings = settings
                    self.draft = updatedDraft
                    CountdownAnalytics.trackCapture(
                        "pinyata_reminders_changed",
                        value: settings.cadence.rawValue
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var inputView: some View {
        if isImport {
            screenshotInputView
        } else {
            naturalLanguageInputView
        }
    }

    private var screenshotInputView: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 18)

            VStack(spacing: 14) {
                Image(systemName: "doc.text.viewfinder")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.cyan)
                    .frame(width: 72, height: 72)
                    .glassEffect(.regular, in: .circle)

                Text("Start with a screenshot")
                    .font(.countdown(.title, weight: .bold))
                    .multilineTextAlignment(.center)

                Text("Upload a screenshot of your flight or booking confirmation. Pinyata will find the trip details and closest matching flights.")
                    .font(.countdown(.body))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            bookingScreenshotPicker

            Label("Powered by Apple Intelligence on this iPhone", systemImage: "apple.intelligence")
                .font(.countdown(.footnote))
                .foregroundStyle(.secondary)

            Spacer(minLength: 18)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 20)
    }

    private var naturalLanguageInputView: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 14) {
                    Image(systemName: "apple.intelligence")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.cyan)
                        .frame(width: 72, height: 72)
                        .glassEffect(.regular, in: .circle)

                    Text("What are we counting down to?")
                        .font(.countdown(.title, weight: .bold))
                        .multilineTextAlignment(.center)

                    Text("Dates, trips, birthdays—say it naturally and Pinyata will set everything up.")
                        .font(.countdown(.body))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                TextEditor(text: $input)
                    .font(.countdown(.body))
                    .focused($inputFocused)
                    .scrollContentBackground(.hidden)
                    .padding(14)
                    .frame(minHeight: 150)
                    .background(.primary.opacity(0.045), in: .rect(cornerRadius: 24))
                    .glassEffect(.regular, in: .rect(cornerRadius: 24))
                    .overlay(alignment: .topLeading) {
                        if input.isEmpty {
                            Text("e.g. Sophie’s birthday is 12 October, remind me at milestones")
                            .font(.countdown(.body))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 19)
                            .padding(.vertical, 22)
                            .allowsHitTesting(false)
                        }
                    }
                    .accessibilityIdentifier("pinyata-magic-input")

                Label("Powered by Apple Intelligence on this iPhone", systemImage: "apple.intelligence")
                    .font(.countdown(.footnote))
                    .foregroundStyle(.secondary)

            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                generate()
            } label: {
                HStack(spacing: 10) {
                    if isWorking {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "apple.intelligence")
                    }
                    Text(isWorking ? "Making the magic…" : "Make my countdown")
                }
                .font(.countdown(.body, weight: .bold))
                .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .tint(.pinyataPurple)
            .controlSize(.large)
            .disabled(input.trimmed.isEmpty || isWorking)
            .accessibilityIdentifier("pinyata-magic-generate")
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial)
        }
    }

    @ViewBuilder
    private var bookingScreenshotPicker: some View {
#if DEBUG
        if let testText = ProcessInfo.processInfo.environment[
            "COUNTDOWN_UI_TEST_PINYATA_BOOKING_TEXT"
        ], !testText.trimmed.isEmpty {
            Button {
                Task { await importTestScreenshot(text: testText) }
            } label: {
                Self.screenshotUploadLabel(isWorking: isWorking)
            }
            .buttonStyle(.plain)
            .disabled(isWorking)
            .accessibilityIdentifier("pinyata-booking-screenshot")
        } else {
            productionScreenshotPicker
        }
#else
        productionScreenshotPicker
#endif
    }

    private var productionScreenshotPicker: some View {
        let working = isWorking
        return PhotosPicker(selection: $selectedScreenshot, matching: .images) {
            Self.screenshotUploadLabel(isWorking: working)
        }
        .buttonStyle(.plain)
        .disabled(isWorking)
        .accessibilityIdentifier("pinyata-booking-screenshot")
    }

    @ViewBuilder
    nonisolated private static func screenshotUploadLabel(
        isWorking: Bool
    ) -> some View {
        VStack(spacing: 14) {
            if isWorking {
                ProgressView()
                    .controlSize(.large)
                    .tint(.cyan)
            } else {
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.cyan)
            }

            VStack(spacing: 4) {
                Text(isWorking ? "Reading screenshot…" : "Upload screenshot")
                    .font(.countdown(.title3, weight: .bold))
                Text(isWorking ? "Finding your trip details" : "Choose from Photos")
                    .font(.countdown(.subheadline))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 176)
        .contentShape(.rect(cornerRadius: 26))
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 26))
    }

    private func proposal(_ draft: PinyataMagicDraft) -> some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    Label("Ready to count down", systemImage: "sparkles")
                        .font(.countdown(.title2, weight: .bold))
                    Text(draft.explanation)
                        .font(.countdown(.subheadline))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                    PinyataDraftCard(
                        draft: draft,
                        isChangeDisabled: isWorking || isRefreshingFlights,
                    onChangeDetails: {
                        CountdownAnalytics.trackClick(
                            "pinyata_magic_proposal_revised",
                            value: purpose.rawValue
                        )
                        draftBeforeRevision = draft
                        self.draft = nil
                        inputFocused = true
                    },
                    onChangeReminders: {
                        CountdownAnalytics.trackClick(
                            "pinyata_change_reminders_tapped",
                            value: draft.notificationSettings.cadence.rawValue
                        )
                        showsReminderEditor = true
                    }
                )

                if draft.category == .holiday {
                    PinyataTripDatesCard(
                        draft: draft,
                        onCheck: {
                            CountdownAnalytics.trackClick(
                                "pinyata_change_dates_tapped",
                                value: draft.startDate
                            )
                            showsTripDateReview = true
                        }
                    )

                    PinyataFlightLookupCard(
                        draft: draft,
                        isRefreshing: isRefreshingFlights,
                        isSkipped: skipsFlightLookup,
                        onChooseDepartureAirport: {
                            CountdownAnalytics.trackClick(
                                "pinyata_choose_departure_airport_tapped",
                                value: draft.departureAirport
                            )
                            showsDepartureAirportPicker = true
                        },
                        onChooseFlights: {
                            CountdownAnalytics.trackClick(
                                "pinyata_choose_flights_tapped",
                                value: draft.flightVerification.analyticsValue
                            )
                            flightSelection = PinyataFlightSelection(
                                draft: draft
                            )
                        },
                        onChooseFlight: { leg in
                            CountdownAnalytics.trackClick(
                                "pinyata_summary_flight_tapped",
                                value: leg.recentDirection
                            )
                            flightSelection = PinyataFlightSelection(
                                draft: draft,
                                initialLeg: leg
                            )
                        },
                        onRetry: {
                            Task { await refreshFlights(from: draft) }
                        },
                        onSkip: {
                            skipsFlightLookup = true
                            CountdownAnalytics.trackClick(
                                "pinyata_flight_lookup_skipped"
                            )
                        },
                        onResume: {
                            skipsFlightLookup = false
                            CountdownAnalytics.trackClick(
                                "pinyata_flight_lookup_resumed"
                            )
                        }
                    )
                }

                Button {
                    Task { await create(draft) }
                } label: {
                    HStack(spacing: 10) {
                        if isWorking {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "checkmark")
                        }
                        Text(isWorking ? "Creating…" : "Create countdown")
                    }
                    .font(.countdown(.body, weight: .bold))
                    .fullWidthTapTarget()
                }
                .buttonStyle(.glassProminent)
                .tint(.pinyataPurple)
                .controlSize(.large)
                .disabled(
                    isWorking
                        || isRefreshingFlights
                        || requiresFlightDecision(for: draft)
                )
                .accessibilityIdentifier("pinyata-magic-create")
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 40)
        }
        .accessibilityIdentifier("pinyata-magic-proposal")
    }

    private func generate() {
        inputFocused = false
        Task {
            await generateDraft(from: input)
        }
    }

    @MainActor
    private func generateDraft(
        from source: String,
        inputSource: PinyataMagicInputSource = .text
    ) async {
        isWorking = true
        errorMessage = nil
        let startedAt = Date()
        let previousDraft = draftBeforeRevision
        CountdownAnalytics.trackPinyataInput(
            source,
            purpose: purpose,
            source: inputSource
        )
        CountdownAnalytics.trackClick(
            "pinyata_magic_generation_started",
            value: purpose.rawValue
        )

        do {
            let result = try await PinyataMagicService.shared.draft(
                from: source,
                purpose: purpose,
                inputSource: inputSource
            )
            _ = try result.event()
            skipsFlightLookup = false
            draftBeforeRevision = nil
            draft = result
            CountdownAnalytics.trackPinyataGenerationResult(
                result,
                purpose: purpose,
                source: inputSource,
                durationMilliseconds: Self.elapsedMilliseconds(since: startedAt),
                previousDraft: previousDraft
            )
            CountdownAnalytics.trackAutomatic(
                "pinyata_magic_generation_succeeded",
                value: purpose.rawValue
            )
        } catch {
            CountdownAnalytics.trackPinyataGenerationFailure(
                error,
                purpose: purpose,
                source: inputSource,
                durationMilliseconds: Self.elapsedMilliseconds(since: startedAt)
            )
            CountdownAnalytics.trackError(
                code: "pinyata-magic-generation-failed",
                component: purpose.rawValue
            )
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? PinyataMagicError.generationFailed.localizedDescription
        }
        isWorking = false
    }

    private func handleClose() {
        inputFocused = false
        if draft == nil, let previousDraft = draftBeforeRevision {
            errorMessage = nil
            draftBeforeRevision = nil
            draft = previousDraft
            CountdownAnalytics.trackClick(
                "pinyata_magic_revision_cancelled",
                value: purpose.rawValue
            )
            return
        }

        CountdownAnalytics.trackClick(
            "pinyata_magic_dismissed",
            value: purpose.rawValue
        )
        dismiss()
    }

    @MainActor
    private func create(_ draft: PinyataMagicDraft) async {
        isWorking = true
        do {
            var event = try draft.event()
            if event.notificationSettings?.isEnabled == true {
                let granted = await LocalNotificationService.shared.requestAuthorization()
                if !granted {
                    event.notificationSettings = .off
                    CountdownAnalytics.trackAutomatic(
                        "reminder_permission_denied",
                        value: "pinyata-magic"
                    )
                }
            }

            try store.save(event)
            CountdownAnalytics.trackClick(
                "pinyata_magic_proposal_accepted",
                value: purpose.rawValue
            )
            CountdownAnalytics.trackAutomatic(
                "pinyata_magic_countdown_created",
                value: event.category.rawValue
            )
            dismiss()
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(420))
                celebrationController.play(colors: event.theme.colors)
            }
        } catch {
            CountdownAnalytics.trackError(
                code: "pinyata-magic-save-failed",
                component: "countdown"
            )
            errorMessage = error.localizedDescription
            isWorking = false
        }
    }

    @MainActor
    private func readScreenshot(_ item: PhotosPickerItem) async {
        isWorking = true
        errorMessage = nil
        CountdownAnalytics.trackClick(
            "pinyata_booking_screenshot_selected"
        )
        defer {
            selectedScreenshot = nil
        }

        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw PinyataMagicError.couldNotReadImage
            }
            let recognized = try await BookingTextExtractor.text(from: data)
            guard !recognized.trimmed.isEmpty else {
                throw PinyataMagicError.couldNotReadImage
            }
            await finishScreenshotImport(recognized)
        } catch {
            isWorking = false
            CountdownAnalytics.trackError(
                code: "pinyata-booking-ocr-failed",
                component: "booking-import"
            )
            errorMessage = PinyataMagicError.couldNotReadImage.localizedDescription
        }
    }

#if DEBUG
    @MainActor
    private func importTestScreenshot(text: String) async {
        isWorking = true
        errorMessage = nil
        CountdownAnalytics.trackClick(
            "pinyata_booking_screenshot_selected"
        )
        await finishScreenshotImport(text)
    }
#endif

    @MainActor
    private func finishScreenshotImport(_ recognized: String) async {
        input = ""
        CountdownAnalytics.trackAutomatic(
            "pinyata_booking_ocr_succeeded"
        )
        CountdownAnalytics.trackCompletion(.pinyataScreenshotRead)
        isWorking = false
        await generateDraft(from: recognized, inputSource: .screenshot)
    }

    @MainActor
    private func confirmTripDates(
        outbound: Date,
        inbound: Date?
    ) async {
        guard var draft else { return }
        skipsFlightLookup = false

        if draft.outboundFlightReference != nil {
            draft.airline = ""
            draft.outboundFlight = ""
            draft.outboundFlightReference = nil
            draft.outboundFlightSource = .none
            draft.arrivalAirport = ""
        }
        if draft.returnFlightReference != nil {
            draft.returnAirline = ""
            draft.returnFlight = ""
            draft.returnFlightReference = nil
            draft.returnFlightSource = .none
        }

        draft.startDate = PublicTravelDateFormatter.string(from: outbound)
        draft.endDate = inbound.map {
            PublicTravelDateFormatter.string(from: $0)
        } ?? ""
        draft.repeatsYearly = false
        draft.outboundFlightOptions = []
        draft.returnFlightOptions = []
        CountdownAnalytics.trackClick(
            "pinyata_trip_dates_confirmed",
            value: inbound == nil ? "one-way" : "return"
        )
        CountdownAnalytics.trackCapture(
            "pinyata_trip_outbound_date_confirmed",
            value: draft.startDate
        )
        CountdownAnalytics.trackCapture(
            "pinyata_trip_return_date_confirmed",
            value: draft.endDate.isEmpty ? "none" : draft.endDate
        )
        await refreshFlights(from: draft)
    }

    @MainActor
    private func selectDepartureAirport(_ airport: TravelAirport) async {
        guard var draft else { return }
        skipsFlightLookup = false
        draft.departureAirport = airport.code
        draft.airline = ""
        draft.outboundFlight = ""
        draft.outboundFlightReference = nil
        draft.outboundFlightSource = .none
        draft.arrivalAirport = ""
        draft.returnAirline = ""
        draft.returnFlight = ""
        draft.returnFlightReference = nil
        draft.returnFlightSource = .none
        draft.outboundFlightOptions = []
        draft.returnFlightOptions = []
        CountdownAnalytics.trackClick(
            "pinyata_departure_airport_selected",
            value: airport.code
        )
        CountdownAnalytics.trackCapture(
            "pinyata_departure_airport_name",
            value: airport.name
        )
        CountdownAnalytics.trackCapture(
            "pinyata_departure_airport_city",
            value: airport.city
        )
        await refreshFlights(from: draft)
    }

    @MainActor
    private func finishFlightSelection(_ selectedDraft: PinyataMagicDraft) async {
        skipsFlightLookup = false
        await refreshFlights(from: selectedDraft)
    }

    @MainActor
    private func refreshFlights(from draft: PinyataMagicDraft) async {
        isRefreshingFlights = true
        self.draft = draft
        let startedAt = Date()
        CountdownAnalytics.trackClick(
            "pinyata_flight_lookup_requested",
            value: draft.departureAirport
        )
        do {
            self.draft = try await PinyataMagicService.shared.refreshFlightLookup(
                in: draft
            )
            if let result = self.draft {
                CountdownAnalytics.trackPinyataFlightLookupResult(
                    result,
                    durationMilliseconds: Self.elapsedMilliseconds(since: startedAt),
                    context: "creation-summary"
                )
            }
            CountdownAnalytics.trackAutomatic(
                "pinyata_flight_lookup_completed",
                value: self.draft?.flightVerification.analyticsValue
            )
        } catch {
            CountdownAnalytics.trackAutomatic(
                "pinyata_flight_lookup_duration_ms",
                value: String(Self.elapsedMilliseconds(since: startedAt))
            )
            CountdownAnalytics.trackCapture(
                "pinyata_flight_lookup_error_detail",
                value: String(describing: error)
            )
            CountdownAnalytics.trackError(
                code: "pinyata-flight-refresh-failed",
                component: "flight-lookup",
                supplier: "travel-api"
            )
            var failedDraft = draft
            failedDraft.flightVerification = .lookupFailed
            self.draft = failedDraft
        }
        isRefreshingFlights = false
    }

    private static func elapsedMilliseconds(since date: Date) -> Int {
        max(Int(Date().timeIntervalSince(date) * 1_000), 0)
    }

    private func requiresFlightDecision(for draft: PinyataMagicDraft) -> Bool {
        guard draft.category == .holiday, !skipsFlightLookup else { return false }
        switch draft.flightVerification {
        case .needsTravelDates, .needsDepartureAirport, .selectionRequired:
            return true
        case .unverified:
            return !draft.outboundFlightOptions.isEmpty
                || !draft.returnFlightOptions.isEmpty
        case .notNeeded, .predicted, .verified, .noFlights, .lookupFailed:
            return false
        }
    }
}

private struct PinyataTripDatesCard: View {
    let draft: PinyataMagicDraft
    let onCheck: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "calendar")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.orange)
                    .frame(width: 38, height: 38)
                    .background(.orange.opacity(0.12), in: .circle)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Trip dates")
                        .font(.countdown(.body, weight: .bold))
                    Text("Used for your countdown and flight search")
                        .font(.countdown(.caption))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 6) {
                dateRow(
                    "Flying out",
                    value: PinyataTripDateFormatting.display(draft.startDate),
                    identifier: "pinyata-trip-outbound-summary"
                )
                if !draft.endDate.trimmed.isEmpty {
                    dateRow(
                        "Coming back",
                        value: PinyataTripDateFormatting.display(draft.endDate),
                        identifier: "pinyata-trip-return-summary"
                    )
                }
            }

            Button(action: onCheck) {
                Label(
                    "Change dates",
                    systemImage: "calendar"
                )
                .font(.countdown(.subheadline, weight: .bold))
                .fullWidthTapTarget(minHeight: 48)
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier("pinyata-trip-dates-edit")
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .accessibilityElement(children: .contain)
    }

    private func dateRow(
        _ label: String,
        value: String,
        identifier: String
    ) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.countdown(.subheadline))
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.countdown(.subheadline, weight: .bold))
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

private struct PinyataTripDateReviewView: View {
    let onConfirm: (Date, Date?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var outbound: Date
    @State private var hasReturn: Bool
    @State private var inbound: Date

    private let minimumDate = Calendar.current.startOfDay(for: .now)

    init(
        draft: PinyataMagicDraft,
        onConfirm: @escaping (Date, Date?) -> Void
    ) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let parsedOutbound = PinyataTripDateFormatting.date(draft.startDate)
            .map { max(calendar.startOfDay(for: $0), today) }
            ?? today
        let parsedInbound = PinyataTripDateFormatting.date(draft.endDate)
            .map { max(calendar.startOfDay(for: $0), parsedOutbound) }
            ?? calendar.date(byAdding: .day, value: 7, to: parsedOutbound)!

        self.onConfirm = onConfirm
        _outbound = State(initialValue: parsedOutbound)
        _hasReturn = State(initialValue: !draft.endDate.trimmed.isEmpty)
        _inbound = State(initialValue: parsedInbound)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CountdownGridBackdrop()
                    .ignoresSafeArea()

                VStack(spacing: 20) {
                    VStack(spacing: 8) {
                        Text("Change trip dates")
                            .font(.countdown(.title2, weight: .bold))
                        Text("Update these and I’ll refresh the flight search.")
                            .font(.countdown(.subheadline))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    VStack(spacing: 0) {
                        datePickerRow(
                            title: "Flying out",
                            systemImage: "airplane.departure",
                            selection: $outbound,
                            range: minimumDate...
                        )

                        Divider().padding(.leading, 52)

                        Toggle(isOn: $hasReturn) {
                            Label("Return trip", systemImage: "airplane.arrival")
                                .font(.countdown(.body, weight: .semibold))
                        }
                        .tint(.cyan)
                        .frame(minHeight: 58)

                        if hasReturn {
                            Divider().padding(.leading, 52)
                            datePickerRow(
                                title: "Coming back",
                                systemImage: "calendar.badge.checkmark",
                                selection: $inbound,
                                range: outbound...
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .glassEffect(.regular, in: .rect(cornerRadius: 24))

                    Text(dateSummary)
                        .font(.countdown(.body, weight: .bold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.primary)

                    Button {
                        onConfirm(outbound, hasReturn ? inbound : nil)
                    } label: {
                        Text(confirmationTitle)
                            .font(.countdown(.body, weight: .bold))
                            .fullWidthTapTarget()
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.pinyataPurple)
                    .controlSize(.large)
                    .accessibilityIdentifier("pinyata-trip-dates-confirm")

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 12)
            }
            .navigationTitle("Trip dates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        CountdownAnalytics.trackClick(
                            "pinyata_trip_dates_sheet_cancelled",
                            value: hasReturn ? "return" : "one-way"
                        )
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Cancel")
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(.ultraThinMaterial)
        .onAppear {
            CountdownAnalytics.trackAutomatic(
                "pinyata_trip_dates_sheet_opened",
                value: hasReturn ? "return" : "one-way"
            )
            trackSelectedDates()
        }
        .onChange(of: outbound) { _, newValue in
            CountdownAnalytics.trackCapture(
                "pinyata_trip_outbound_date_changed",
                value: Self.analyticsDate(newValue)
            )
            if inbound < newValue {
                inbound = Calendar.current.date(
                    byAdding: .day,
                    value: 7,
                    to: newValue
                ) ?? newValue
            }
        }
        .onChange(of: inbound) { _, newValue in
            CountdownAnalytics.trackCapture(
                "pinyata_trip_return_date_changed",
                value: Self.analyticsDate(newValue)
            )
        }
        .onChange(of: hasReturn) { _, newValue in
            CountdownAnalytics.trackCapture(
                "pinyata_trip_return_toggled",
                value: String(newValue)
            )
        }
        .trackCountdownRageTaps()
    }

    private func trackSelectedDates() {
        CountdownAnalytics.trackCapture(
            "pinyata_trip_outbound_date_presented",
            value: Self.analyticsDate(outbound)
        )
        CountdownAnalytics.trackCapture(
            "pinyata_trip_return_date_presented",
            value: hasReturn ? Self.analyticsDate(inbound) : "none"
        )
    }

    private static func analyticsDate(_ date: Date) -> String {
        String(ISO8601DateFormatter().string(from: date).prefix(10))
    }

    private func datePickerRow(
        title: String,
        systemImage: String,
        selection: Binding<Date>,
        range: PartialRangeFrom<Date>
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.cyan)
                .frame(width: 24)
            DatePicker(
                title,
                selection: selection,
                in: range,
                displayedComponents: .date
            )
            .font(.countdown(.body, weight: .semibold))
            .datePickerStyle(.compact)
            .accessibilityIdentifier(
                title == "Flying out"
                    ? "pinyata-trip-outbound-date"
                    : "pinyata-trip-return-date"
            )
        }
        .frame(minHeight: 64)
    }

    private var dateSummary: String {
        let outboundText = PinyataTripDateFormatting.full(outbound)
        guard hasReturn else { return "Flying out \(outboundText)" }
        return "\(outboundText)  →  \(PinyataTripDateFormatting.full(inbound))"
    }

    private var confirmationTitle: String {
        let outboundYear = Calendar.current.component(.year, from: outbound)
        guard hasReturn else { return "Use \(outboundYear) date" }
        let inboundYear = Calendar.current.component(.year, from: inbound)
        if outboundYear == inboundYear {
            return "Use \(outboundYear) dates"
        }
        return "Use \(outboundYear)–\(inboundYear) dates"
    }
}

private enum PinyataTripDateFormatting {
    static func date(_ value: String) -> Date? {
        guard !value.trimmed.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = .current
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter.date(from: value)
    }

    static func display(_ value: String) -> String {
        guard let date = date(value) else { return "Choose a date" }
        return full(date)
    }

    static func full(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide).year())
    }
}

private struct PinyataFlightSelection: Identifiable {
    let id = UUID()
    let draft: PinyataMagicDraft
    var initialLeg: TripFlightLeg?

    init(
        draft: PinyataMagicDraft,
        initialLeg: TripFlightLeg? = nil
    ) {
        self.draft = draft
        self.initialLeg = initialLeg
    }
}

private struct PinyataFlightLookupCard: View {
    let draft: PinyataMagicDraft
    let isRefreshing: Bool
    let isSkipped: Bool
    let onChooseDepartureAirport: () -> Void
    let onChooseFlights: () -> Void
    let onChooseFlight: (TripFlightLeg) -> Void
    let onRetry: () -> Void
    let onSkip: () -> Void
    let onResume: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "airplane")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.cyan)
                    .frame(width: 38, height: 38)
                    .background(.cyan.opacity(0.12), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Flights")
                        .font(.countdown(.body, weight: .bold))
                    Text(headerSubtitle)
                        .font(.countdown(.caption))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if isRefreshing {
                    ProgressView()
                }
            }

            if isSkipped {
                Label("Continuing without flight details", systemImage: "airplane.slash")
                    .font(.countdown(.subheadline, weight: .semibold))
                    .foregroundStyle(.secondary)
                Button(action: onResume) {
                    Text("Find flights instead")
                        .font(.countdown(.subheadline, weight: .bold))
                        .fullWidthTapTarget(minHeight: 44)
                }
                .buttonStyle(.glass)
                .accessibilityIdentifier("pinyata-resume-flight-lookup")
            } else if isRefreshing {
                Text("Finding the most likely flights…")
                    .font(.countdown(.subheadline))
                    .foregroundStyle(.secondary)
            } else {
                flightStatus
                if needsExplicitDecision {
                    Button(action: onSkip) {
                        Text("Continue without flights")
                            .font(.countdown(.subheadline, weight: .semibold))
                            .fullWidthTapTarget(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("pinyata-skip-flight-lookup")
                }
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .accessibilityElement(children: .contain)
    }

    private var needsExplicitDecision: Bool {
        switch draft.flightVerification {
        case .needsDepartureAirport, .selectionRequired:
            true
        case .needsTravelDates:
            false
        case .unverified:
            !draft.outboundFlightOptions.isEmpty || !draft.returnFlightOptions.isEmpty
        case .notNeeded, .predicted, .verified, .noFlights, .lookupFailed:
            false
        }
    }

    @ViewBuilder
    private var flightStatus: some View {
        switch draft.flightVerification {
        case .notNeeded:
            EmptyView()
        case .needsTravelDates:
            Text("Add your full trip dates and I’ll find likely flights.")
                .font(.countdown(.subheadline))
                .foregroundStyle(.secondary)
        case .needsDepartureAirport:
            Text("Where are you flying from? Add your airport and I’ll look up the real flights.")
                .font(.countdown(.subheadline))
                .foregroundStyle(.secondary)
            actionButton(
                "Choose departure airport",
                systemImage: "airplane.departure",
                identifier: "pinyata-choose-departure-airport",
                action: onChooseDepartureAirport
            )
        case .selectionRequired:
            Text("Choose the flights that look right to use their departure times.")
                .font(.countdown(.subheadline))
                .foregroundStyle(.secondary)
            flightChoiceButtons
        case .predicted:
            selectedFlightCards(presentation: .predicted)
            flightChoiceButtons
        case .verified:
            if !draft.outboundFlight.trimmed.isEmpty {
                selectedFlightCards(presentation: .confirmed)
                flightChoiceButtons
            } else {
                Label("Flight check complete", systemImage: "checkmark.circle.fill")
                    .font(.countdown(.subheadline, weight: .semibold))
                    .foregroundStyle(.green)
            }
        case .unverified:
            if hasScreenshotFlights {
                selectedFlightCards(presentation: .screenshot)
                Text("We matched part of your screenshot. Choose the remaining flight from the available options.")
                    .font(.countdown(.subheadline))
                    .foregroundStyle(.orange)
            } else {
                Text("We couldn’t verify that flight number. Choose the right flight from the available options.")
                    .font(.countdown(.subheadline))
                    .foregroundStyle(.orange)
            }
            flightChoiceButtons
            retryButton
        case .noFlights:
            Text("No flights were found from \(draft.departureAirport.uppercased()) on this date.")
                .font(.countdown(.subheadline))
                .foregroundStyle(.secondary)
            retryButton
        case .lookupFailed:
            Text("Flights couldn’t load just now. Check your connection and try again.")
                .font(.countdown(.subheadline))
                .foregroundStyle(.secondary)
            retryButton
        }
    }

    private var headerSubtitle: String {
        if isSkipped {
            return "No flights added"
        }
        switch draft.flightVerification {
        case .predicted:
            return "Predicted — check before you travel"
        case .verified:
            return hasScreenshotFlights ? "From your screenshot" : "Confirmed"
        case .selectionRequired:
            return "Choose your outbound and return"
        case .unverified where hasScreenshotFlights:
            return "One flight needs checking"
        default:
            return "From your route and dates"
        }
    }

    @ViewBuilder
    private func selectedFlightCards(
        presentation: FlightCardPresentation
    ) -> some View {
        VStack(spacing: 10) {
            let outboundPresentation = flightPresentation(
                source: draft.outboundFlightSource,
                fallback: presentation
            )
            if let outboundFlight = selectedFlight(
                in: draft.outboundFlightOptions,
                reference: draft.outboundFlightReference,
                number: draft.outboundFlight
            ) {
                Button {
                    onChooseFlight(.outbound)
                } label: {
                    FlightResultCard(
                        flight: outboundFlight,
                        leg: .outbound,
                        isSelected: false,
                        presentation: outboundPresentation
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pinyata-flight-card-outbound")
                .accessibilityHint("Change outbound flight")
            } else if !draft.outboundFlight.trimmed.isEmpty {
                Button {
                    onChooseFlight(.outbound)
                } label: {
                    fallbackFlightCard(
                        number: draft.outboundFlight,
                        airline: draft.airline,
                        route: routeText(
                            from: draft.departureAirport,
                            to: draft.arrivalAirport
                        ),
                        presentation: outboundPresentation
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pinyata-flight-card-outbound")
                .accessibilityHint("Change outbound flight")
            }

            let returnPresentation = flightPresentation(
                source: draft.returnFlightSource,
                fallback: presentation
            )
            if let returnFlight = selectedFlight(
                in: draft.returnFlightOptions,
                reference: draft.returnFlightReference,
                number: draft.returnFlight
            ) {
                Button {
                    onChooseFlight(.return)
                } label: {
                    FlightResultCard(
                        flight: returnFlight,
                        leg: .return,
                        isSelected: false,
                        presentation: returnPresentation
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pinyata-flight-card-return")
                .accessibilityHint("Change return flight")
            } else if !draft.returnFlight.trimmed.isEmpty {
                Button {
                    onChooseFlight(.return)
                } label: {
                    fallbackFlightCard(
                        number: draft.returnFlight,
                        airline: draft.returnAirline,
                        route: routeText(
                            from: draft.arrivalAirport,
                            to: draft.departureAirport
                        ),
                        presentation: returnPresentation
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pinyata-flight-card-return")
                .accessibilityHint("Change return flight")
            }
        }
    }

    private var hasScreenshotFlights: Bool {
        draft.outboundFlightSource == .screenshot
            || draft.returnFlightSource == .screenshot
    }

    private func flightPresentation(
        source: PinyataFlightSource,
        fallback: FlightCardPresentation
    ) -> FlightCardPresentation {
        switch source {
        case .none:
            fallback
        case .predicted:
            .predicted
        case .screenshot:
            .screenshot
        case .confirmed:
            .confirmed
        }
    }

    private func selectedFlight(
        in flights: [PublicFlight],
        reference: String?,
        number: String
    ) -> PublicFlight? {
        if let reference,
           let match = flights.first(where: {
               $0.flight.reference == reference
           }) {
            return match
        }
        let normalizedNumber = normalizedFlightNumber(number)
        return flights.first {
            normalizedFlightNumber($0.displayNumber) == normalizedNumber
        }
    }

    private func normalizedFlightNumber(_ value: String) -> String {
        value.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    private func routeText(from: String, to: String) -> String {
        let from = from.trimmed.uppercased()
        let to = to.trimmed.uppercased()
        if !from.isEmpty, !to.isEmpty {
            return "\(from) → \(to)"
        }
        return [from, to].first(where: { !$0.isEmpty }) ?? "Flight"
    }

    private func fallbackFlightCard(
        number: String,
        airline: String,
        route: String,
        presentation: FlightCardPresentation
    ) -> some View {
        let accent: Color
        let status: String
        let statusIcon: String
        switch presentation {
        case .predicted:
            accent = .orange
            status = "Predicted"
            statusIcon = "apple.intelligence"
        case .screenshot:
            accent = .cyan
            status = "Potential Match"
            statusIcon = "doc.text.viewfinder"
        case .confirmed, .standard:
            accent = .green
            status = "Confirmed"
            statusIcon = "checkmark.seal.fill"
        }

        return VStack(alignment: .leading, spacing: 8) {
            Label(status, systemImage: statusIcon)
                .font(.countdown(.caption, weight: .bold))
                .foregroundStyle(accent)
            HStack(alignment: .firstTextBaseline) {
                Text(number.uppercased())
                    .font(.countdown(.title3, weight: .bold))
                Spacer(minLength: 12)
                Text(route)
                    .font(.countdown(.subheadline, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            if !airline.trimmed.isEmpty {
                Text(airline)
                    .font(.countdown(.caption))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accent.opacity(0.08), in: .rect(cornerRadius: 16))
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(accent.opacity(0.6), lineWidth: 1.5)
        }
    }

    @ViewBuilder
    private var flightChoiceButtons: some View {
        if !draft.outboundFlightOptions.isEmpty
            || !draft.returnFlightOptions.isEmpty {
            actionButton(
                flightChoiceTitle,
                systemImage: "arrow.left.arrow.right",
                identifier: "pinyata-choose-flights",
                action: onChooseFlights
            )
        }
    }

    private var flightChoiceTitle: String {
        if draft.flightVerification == .predicted {
            return "Check or change flights"
        }
        if draft.flightVerification == .verified {
            return "Change flights"
        }
        if draft.outboundFlightReference != nil,
           !draft.returnFlightOptions.isEmpty {
            return "Update return flight"
        }
        if draft.endDate.trimmed.isEmpty {
            return "Update outbound flight"
        }
        return "Update outbound and return"
    }

    private var retryButton: some View {
        actionButton(
            "Try flight lookup again",
            systemImage: "arrow.clockwise",
            identifier: "pinyata-retry-flight-lookup",
            action: onRetry
        )
    }

    private func actionButton(
        _ title: String,
        systemImage: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.countdown(.subheadline, weight: .bold))
                .fullWidthTapTarget(minHeight: 48)
        }
        .buttonStyle(.glass)
        .accessibilityIdentifier(identifier)
    }
}

private struct PinyataFlightSelectionView: View {
    let selection: PinyataFlightSelection
    let onComplete: (PinyataMagicDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: PinyataMagicDraft
    @State private var leg: TripFlightLeg
    @State private var searchText = ""
    @State private var selectedID: String?
    @State private var isLoading = false
    @State private var errorMessage: String?
    private let predictedOutboundReference: String?
    private let predictedReturnReference: String?
    private let predictedOutboundNumber: String?
    private let predictedReturnNumber: String?

    init(
        selection: PinyataFlightSelection,
        onComplete: @escaping (PinyataMagicDraft) -> Void
    ) {
        self.selection = selection
        self.onComplete = onComplete
        _draft = State(initialValue: selection.draft)
        let isPrediction = selection.draft.flightVerification == .predicted
        predictedOutboundReference = isPrediction
            ? selection.draft.outboundFlightReference
            : nil
        predictedReturnReference = isPrediction
            ? selection.draft.returnFlightReference
            : nil
        let outboundNumber = selection.draft.outboundFlight.trimmed
        let returnNumber = selection.draft.returnFlight.trimmed
        predictedOutboundNumber = isPrediction && !outboundNumber.isEmpty
            ? outboundNumber
            : nil
        predictedReturnNumber = isPrediction && !returnNumber.isEmpty
            ? returnNumber
            : nil
        let startsWithReturn = selection.draft.outboundFlightOptions.isEmpty
            && !selection.draft.returnFlightOptions.isEmpty
        _leg = State(
            initialValue: selection.initialLeg
                ?? (startsWithReturn ? .return : .outbound)
        )
    }

    private var flights: [PublicFlight] {
        switch leg {
        case .outbound:
            draft.outboundFlightOptions
        case .return:
            draft.returnFlightOptions
        }
    }

    private var visibleFlights: [PublicFlight] {
        let query = searchText.trimmed
        guard !query.isEmpty else { return flights }
        return flights.filter {
            $0.displayNumber.localizedCaseInsensitiveContains(query)
                || $0.flight.carrier.name.localizedCaseInsensitiveContains(query)
                || $0.departure.city.localizedCaseInsensitiveContains(query)
                || $0.arrival.city.localizedCaseInsensitiveContains(query)
                || $0.arrival.airportIATA.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CountdownGridBackdrop()
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Label(selectionGuidance, systemImage: guidanceIcon)
                        .font(.countdown(.subheadline, weight: .semibold))
                        .foregroundStyle(.orange)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))

                        if selection.initialLeg == nil {
                            flightSteps
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text(leg == .outbound ? "Update outbound" : "Update return")
                                .font(.countdown(.title2, weight: .bold))
                                .accessibilityIdentifier(
                                    leg == .outbound
                                        ? "pinyata-flight-stage-outbound"
                                        : "pinyata-flight-stage-return"
                                )
                            Text(flightSummary)
                                .font(.countdown(.subheadline))
                                .foregroundStyle(.secondary)
                        }

                        if flights.count > 8 {
                            HStack(spacing: 10) {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(.secondary)
                                TextField("Airline, flight or destination", text: $searchText)
                                    .font(.countdown(.body))
                                    .onSubmit {
                                        CountdownAnalytics.trackCapture(
                                            "pinyata_flight_search_submitted",
                                            value: searchText.trimmed
                                        )
                                        CountdownAnalytics.trackAutomatic(
                                            "pinyata_flight_search_result_count",
                                            value: String(visibleFlights.count)
                                        )
                                    }
                            }
                            .padding(.horizontal, 16)
                            .frame(height: 50)
                            .glassEffect(.regular, in: .capsule)
                        }

                        if isLoading {
                            VStack(spacing: 14) {
                                ProgressView()
                                    .controlSize(.large)
                                Text("Finding your return flights…")
                                    .font(.countdown(.body, weight: .semibold))
                                Text("Using the airport and arrival details from your outbound flight.")
                                    .font(.countdown(.subheadline))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 56)
                            .accessibilityIdentifier("pinyata-return-flight-loading")
                        } else if flights.isEmpty {
                            VStack(spacing: 14) {
                                Image(systemName: "airplane.circle")
                                    .font(.system(size: 34, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Text("No return flights found")
                                    .font(.countdown(.title3, weight: .bold))
                                Text(
                                    errorMessage
                                        ?? "No flight options were returned for that date. Try the search again."
                                )
                                .font(.countdown(.subheadline))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                Button {
                                    Task { await loadReturnFlights() }
                                } label: {
                                    Label("Try again", systemImage: "arrow.clockwise")
                                        .font(.countdown(.body, weight: .bold))
                                        .fullWidthTapTarget(minHeight: 48)
                                }
                                .buttonStyle(.glass)
                                .accessibilityIdentifier("pinyata-retry-return-flights")
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 38)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(visibleFlights.prefix(40)) { flight in
                                    Button {
                                        select(flight)
                                    } label: {
                                        FlightResultCard(
                                            flight: flight,
                                            leg: leg,
                                            isSelected: selectedID.map {
                                                $0 == flight.id
                                            } ?? isCurrentFlight(flight),
                                            presentation: isPredictedFlight(
                                                flight,
                                                for: leg
                                            ) ? .predicted : .standard
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(selectedID != nil)
                                    .accessibilityIdentifier(
                                        "pinyata-flight-result-\(flight.displayNumber)"
                                    )
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 36)
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if !searchText.trimmed.isEmpty {
                            CountdownAnalytics.trackCapture(
                                "pinyata_flight_search_abandoned",
                                value: searchText.trimmed
                            )
                        }
                        CountdownAnalytics.trackClick(
                            "pinyata_flight_selection_cancelled",
                            value: leg.recentDirection
                        )
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Cancel")
                }
            }
        }
        .interactiveDismissDisabled(isLoading || selectedID != nil)
        .onAppear {
            CountdownAnalytics.trackAutomatic(
                "pinyata_flight_selection_opened",
                value: leg.recentDirection
            )
            CountdownAnalytics.trackAutomatic(
                "pinyata_flight_selection_option_count",
                value: String(flights.count)
            )
            CountdownAnalytics.trackAutomatic(
                "pinyata_flight_selection_was_predicted",
                value: String(selection.draft.flightVerification == .predicted)
            )
        }
    }

    private var flightSteps: some View {
        HStack(spacing: 10) {
            flightStep(
                number: 1,
                title: "Outbound",
                isCurrent: leg == .outbound,
                isComplete: leg == .return
            )

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.tertiary)

            flightStep(
                number: 2,
                title: "Return",
                isCurrent: leg == .return,
                isComplete: false
            )
        }
        .accessibilityElement(children: .contain)
    }

    private func flightStep(
        number: Int,
        title: String,
        isCurrent: Bool,
        isComplete: Bool
    ) -> some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(
                        isCurrent
                            ? Color.cyan
                            : Color.primary.opacity(isComplete ? 0.12 : 0.06)
                    )
                if isComplete {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                } else {
                    Text("\(number)")
                        .font(.countdown(.caption, weight: .bold))
                }
            }
            .frame(width: 26, height: 26)
            .foregroundStyle(isCurrent ? Color.white : Color.primary)

            Text(title)
                .font(.countdown(.subheadline, weight: .bold))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .glassEffect(.regular, in: .capsule)
    }

    private var flightSummary: String {
        let count = flights.count
        let results = "\(count) flight option\(count == 1 ? "" : "s")"
        guard let first = flights.first else { return results }
        switch leg {
        case .outbound:
            return "\(first.departure.airportIATA) → \(first.arrival.airportIATA) · \(results)"
        case .return:
            return "\(first.departure.airportIATA) → \(first.arrival.airportIATA) · \(results)"
        }
    }

    private func select(_ flight: PublicFlight) {
        guard selectedID == nil else { return }
        selectedID = flight.id
        errorMessage = nil
        CountdownAnalytics.trackClick(
            "pinyata_flight_result_tapped",
            value: "\(leg.recentDirection):\(flight.displayNumber)"
        )
        CountdownAnalytics.trackClick(
            "pinyata_flight_selected",
            value: "\(leg.recentDirection):\(flight.displayNumber)"
        )
        CountdownAnalytics.trackCapture(
            "pinyata_flight_selected_reference",
            value: flight.flight.reference
        )
        CountdownAnalytics.trackCapture(
            "pinyata_flight_selected_airline",
            value: flight.flight.carrier.name
        )
        CountdownAnalytics.trackCapture(
            "pinyata_flight_selected_route",
            value: "\(flight.departure.airportIATA)-\(flight.arrival.airportIATA)"
        )
        CountdownAnalytics.trackCapture(
            "pinyata_flight_selected_departure",
            value: "\(flight.departure.date)T\(flight.departure.time)"
        )
        CountdownAnalytics.trackCapture(
            "pinyata_flight_selected_arrival",
            value: "\(flight.arrival.date)T\(flight.arrival.time)"
        )
        CountdownAnalytics.trackAutomatic(
            "pinyata_flight_selected_was_prediction",
            value: String(isPredictedFlight(flight, for: leg))
        )
        if !searchText.trimmed.isEmpty {
            CountdownAnalytics.trackCapture(
                "pinyata_flight_selected_search_text",
                value: searchText.trimmed
            )
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            switch leg {
            case .outbound:
                draft.flightVerification = .verified
                draft.outboundFlightSource = .confirmed
                if selection.initialLeg == .outbound {
                    draft.selectOutboundFlight(flight)
                    onComplete(draft)
                    return
                }
                draft.returnAirline = ""
                draft.returnFlight = ""
                draft.returnFlightReference = nil
                draft.returnFlightOptions = []
                draft.selectOutboundFlight(flight)
                guard !draft.endDate.trimmed.isEmpty else {
                    onComplete(draft)
                    return
                }
                selectedID = nil
                await loadReturnFlights()
            case .return:
                draft.flightVerification = .verified
                draft.returnFlightSource = .confirmed
                draft.selectReturnFlight(flight)
                onComplete(draft)
            }
        }
    }

    @MainActor
    private func loadReturnFlights() async {
        isLoading = true
        errorMessage = nil
        searchText = ""
        let startedAt = Date()
        CountdownAnalytics.trackClick(
            "pinyata_return_flight_lookup_requested",
            value: draft.arrivalAirport
        )
        withAnimation(.snappy) {
            leg = .return
        }

        do {
            let refreshed = try await PinyataMagicService.shared
                .refreshFlightLookup(
                    in: draft,
                    automaticallyPredict: false
                )
            draft = refreshed
            CountdownAnalytics.trackPinyataFlightLookupResult(
                refreshed,
                durationMilliseconds: Self.elapsedMilliseconds(since: startedAt),
                context: "return-selection"
            )
            CountdownAnalytics.trackAutomatic(
                "pinyata_return_flight_lookup_completed",
                value: String(refreshed.returnFlightOptions.count)
            )
            if refreshed.returnFlightReference != nil,
               refreshed.returnFlightOptions.isEmpty {
                onComplete(refreshed)
            } else if refreshed.returnFlightOptions.isEmpty {
                errorMessage = "No return flights were found for this date and route."
            }
        } catch {
            CountdownAnalytics.trackAutomatic(
                "pinyata_flight_lookup_duration_ms",
                value: String(Self.elapsedMilliseconds(since: startedAt))
            )
            CountdownAnalytics.trackCapture(
                "pinyata_return_flight_lookup_error_detail",
                value: String(describing: error)
            )
            CountdownAnalytics.trackError(
                code: "pinyata-return-flight-lookup-failed",
                component: "flight-selection",
                supplier: "travel-api"
            )
            errorMessage = "Return flights couldn’t load. Check your connection and try again."
        }
        isLoading = false
    }

    private static func elapsedMilliseconds(since date: Date) -> Int {
        max(Int(Date().timeIntervalSince(date) * 1_000), 0)
    }

    private func isCurrentFlight(_ flight: PublicFlight) -> Bool {
        switch leg {
        case .outbound:
            flight.flight.reference == draft.outboundFlightReference
        case .return:
            flight.flight.reference == draft.returnFlightReference
        }
    }

    private func isPredictedFlight(
        _ flight: PublicFlight,
        for leg: TripFlightLeg
    ) -> Bool {
        let reference: String?
        let number: String?
        switch leg {
        case .outbound:
            reference = predictedOutboundReference
            number = predictedOutboundNumber
        case .return:
            reference = predictedReturnReference
            number = predictedReturnNumber
        }

        if let reference, flight.flight.reference == reference {
            return true
        }
        guard let number else { return false }
        return normalizedFlightNumber(flight.displayNumber)
            == normalizedFlightNumber(number)
    }

    private func normalizedFlightNumber(_ value: String) -> String {
        value.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    private var navigationTitle: String {
        switch selection.initialLeg {
        case .outbound:
            return "Change outbound flight"
        case .return:
            return "Change return flight"
        case nil:
            return "Update flights"
        }
    }

    private var selectionGuidance: String {
        switch selection.initialLeg {
        case .outbound:
            return "Choose the outbound flight that matches your plans."
        case .return:
            return "Choose the return flight that matches your plans."
        case nil:
            return "Pinyata predicted these from your route and dates. Check both before travelling."
        }
    }

    private var guidanceIcon: String {
        selection.initialLeg == nil ? "apple.intelligence" : "airplane"
    }
}

private struct PinyataDepartureAirportPicker: View {
    let onSelect: (TravelAirport) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var airports: [TravelAirport] {
        let query = searchText.trimmed
        guard !query.isEmpty else { return TravelAirport.all }
        return TravelAirport.all.filter {
            $0.code.localizedCaseInsensitiveContains(query)
                || $0.name.localizedCaseInsensitiveContains(query)
                || $0.city.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(airports) { airport in
                    Button {
                        onSelect(airport)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(airport.name)
                                    .font(.countdown(.body, weight: .semibold))
                                if airport.city != airport.name {
                                    Text(airport.city)
                                        .font(.countdown(.caption))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(airport.code)
                                .font(.countdown(.subheadline, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .foregroundStyle(.primary)
                        .fullWidthTapTarget(minHeight: 56, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("pinyata-airport-\(airport.code)")
                }
            }
            .searchable(text: $searchText, prompt: "Airport or city")
            .onSubmit(of: .search) {
                CountdownAnalytics.trackCapture(
                    "pinyata_airport_search_submitted",
                    value: searchText.trimmed
                )
                CountdownAnalytics.trackAutomatic(
                    "pinyata_airport_search_result_count",
                    value: String(airports.count)
                )
            }
            .navigationTitle("Flying from")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if !searchText.trimmed.isEmpty {
                            CountdownAnalytics.trackCapture(
                                "pinyata_airport_search_abandoned",
                                value: searchText.trimmed
                            )
                        }
                        CountdownAnalytics.trackClick(
                            "pinyata_airport_picker_cancelled"
                        )
                        dismiss()
                    }
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(.ultraThinMaterial)
        .onAppear {
            CountdownAnalytics.trackAutomatic(
                "pinyata_airport_picker_opened",
                value: String(TravelAirport.all.count)
            )
        }
    }
}

struct PinyataMagicEditSheet: View {
    let event: CountdownEvent
    let onApply: (PinyataMagicDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var instruction = ""
    @State private var proposal: PinyataMagicDraft?
    @State private var changes: [PinyataMagicChange] = []
    @State private var isWorking = false
    @State private var errorMessage: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                CountdownGridBackdrop()
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 22) {
                        if let proposal {
                            editProposal(proposal)
                        } else {
                            editInput
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 40)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if proposal == nil {
                        editGenerateButton
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .background(.ultraThinMaterial)
                    }
                }
            }
            .navigationTitle("Edit with Pinyata")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        CountdownAnalytics.trackClick(
                            "pinyata_magic_edit_cancelled",
                            value: proposal == nil ? "input" : "proposal"
                        )
                        dismiss()
                    }
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
        }
        .interactiveDismissDisabled(isWorking)
        .alert("Pinyata needs a hand", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Please try again.")
        }
        .onAppear {
            focused = true
            CountdownAnalytics.trackPage(.pinyataMagic)
            CountdownAnalytics.trackAutomatic(
                "pinyata_magic_opened",
                value: PinyataMagicPurpose.edit.rawValue
            )
        }
    }

    private var editInput: some View {
        VStack(spacing: 20) {
            Image(systemName: "apple.intelligence")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(event.theme.primaryColor)
                .frame(width: 72, height: 72)
                .glassEffect(.regular, in: .circle)

            Text("What should I change?")
                .font(.countdown(.title, weight: .bold))

            Text("Say it naturally. Nothing changes until you review and apply it.")
                .font(.countdown(.body))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            TextEditor(text: $instruction)
                .font(.countdown(.body))
                .focused($focused)
                .scrollContentBackground(.hidden)
                .padding(14)
                .frame(minHeight: 140)
                .background(.primary.opacity(0.045), in: .rect(cornerRadius: 24))
                .glassEffect(.regular, in: .rect(cornerRadius: 24))
                .overlay(alignment: .topLeading) {
                    if instruction.isEmpty {
                        Text("e.g. Move it to Friday and make reminders weekly")
                            .font(.countdown(.body))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 19)
                            .padding(.vertical, 22)
                            .allowsHitTesting(false)
                    }
                }
                .accessibilityIdentifier("pinyata-magic-edit-input")

        }
    }

    private var editGenerateButton: some View {
        Button {
            generateEdit()
        } label: {
            HStack(spacing: 10) {
                if isWorking {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "apple.intelligence")
                }
                Text(isWorking ? "Working it out…" : "Preview changes")
            }
            .font(.countdown(.body, weight: .bold))
            .fullWidthTapTarget()
        }
        .buttonStyle(.glassProminent)
        .tint(.pinyataPurple)
        .controlSize(.large)
        .disabled(instruction.trimmed.isEmpty || isWorking)
        .accessibilityIdentifier("pinyata-magic-edit-generate")
    }

    private func editProposal(_ proposal: PinyataMagicDraft) -> some View {
        VStack(spacing: 20) {
            VStack(spacing: 7) {
                Text(changes.isEmpty ? "Already sorted" : "Here’s what will change")
                    .font(.countdown(.title2, weight: .bold))
                Text(
                    changes.isEmpty
                        ? "Your countdown already matches that request."
                        : "Review every change before it touches your countdown."
                )
                .font(.countdown(.subheadline))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }

            if !changes.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(changes.enumerated()), id: \.element.id) { index, change in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(change.label.uppercased())
                                .font(.countdown(.caption2, weight: .bold))
                                .foregroundStyle(.secondary)
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(change.before)
                                    .foregroundStyle(.secondary)
                                    .strikethrough()
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                Text(change.after)
                                    .fontWeight(.semibold)
                            }
                            .font(.countdown(.body))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)

                        if index < changes.count - 1 {
                            Divider().padding(.leading, 16)
                        }
                    }
                }
                .glassEffect(.regular, in: .rect(cornerRadius: 24))
            }

            Button {
                CountdownAnalytics.trackClick(
                    "pinyata_magic_edit_applied",
                    value: String(changes.count)
                )
                CountdownAnalytics.trackCompletion(.pinyataEditApplied)
                onApply(proposal)
                dismiss()
            } label: {
                Text("Apply changes")
                    .font(.countdown(.body, weight: .bold))
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .tint(.pinyataPurple)
            .controlSize(.large)
            .disabled(changes.isEmpty)
            .accessibilityIdentifier("pinyata-magic-edit-apply")

            Button {
                self.proposal = nil
                changes = []
                focused = true
                CountdownAnalytics.trackClick(
                    "pinyata_magic_edit_try_different_wording"
                )
            } label: {
                Text("Try different wording")
                    .font(.countdown(.body, weight: .semibold))
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glass)
        }
    }

    private func generateEdit() {
        focused = false
        isWorking = true
        let startedAt = Date()
        CountdownAnalytics.trackPinyataInput(
            instruction,
            purpose: .edit,
            source: .text
        )
        CountdownAnalytics.trackClick(
            "pinyata_magic_generation_started",
            value: PinyataMagicPurpose.edit.rawValue
        )

        Task {
            do {
                let result = try await PinyataMagicService.shared.draft(
                    from: instruction,
                    purpose: .edit,
                    existingEvent: event
                )
                let resultChanges = try result.changes(from: event)
                proposal = result
                changes = resultChanges
                CountdownAnalytics.trackPinyataGenerationResult(
                    result,
                    purpose: .edit,
                    source: .text,
                    durationMilliseconds: Self.elapsedMilliseconds(
                        since: startedAt
                    ),
                    previousDraft: PinyataMagicDraft(event: event)
                )
                CountdownAnalytics.trackPinyataEditChanges(resultChanges)
                CountdownAnalytics.trackAutomatic(
                    "pinyata_magic_generation_succeeded",
                    value: PinyataMagicPurpose.edit.rawValue
                )
            } catch {
                CountdownAnalytics.trackPinyataGenerationFailure(
                    error,
                    purpose: .edit,
                    source: .text,
                    durationMilliseconds: Self.elapsedMilliseconds(
                        since: startedAt
                    )
                )
                CountdownAnalytics.trackError(
                    code: "pinyata-magic-edit-failed",
                    component: "editor"
                )
                errorMessage = (error as? LocalizedError)?.errorDescription
                    ?? PinyataMagicError.generationFailed.localizedDescription
            }
            isWorking = false
        }
    }

    private static func elapsedMilliseconds(since date: Date) -> Int {
        max(Int(Date().timeIntervalSince(date) * 1_000), 0)
    }
}

struct PinyataReminderSuggestionCard: View {
    let event: CountdownEvent
    @Binding var settings: EventNotificationSettings

    @State private var suggestion: PinyataReminderSuggestion?
    @State private var isWorking = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let suggestion {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "apple.intelligence")
                        .foregroundStyle(.cyan)
                        .frame(width: 30, height: 30)
                        .background(.cyan.opacity(0.12), in: .circle)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(suggestion.settings.cadence.title) at \(reminderTime(suggestion.settings))")
                            .font(.countdown(.subheadline, weight: .bold))
                        Text(suggestion.reason)
                            .font(.countdown(.caption))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }

                Button {
                    settings = suggestion.settings
                    CountdownAnalytics.trackClick(
                        "pinyata_reminder_suggestion_applied",
                        value: settings.cadence.rawValue
                    )
                    CountdownAnalytics.trackCompletion(.pinyataReminderApplied)
                    CountdownAnalytics.trackCapture(
                        "pinyata_reminder_applied_reason",
                        value: suggestion.reason
                    )
                    CountdownAnalytics.trackAutomatic(
                        "pinyata_reminder_applied_time",
                        value: String(
                            format: "%02d:%02d",
                            settings.hour,
                            settings.minute
                        )
                    )
                    self.suggestion = nil
                } label: {
                    Label("Use this schedule", systemImage: "checkmark")
                        .font(.countdown(.body, weight: .semibold))
                        .foregroundStyle(.cyan)
                        .fullWidthTapTarget(minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pinyata-reminder-apply")
            } else {
                Button {
                    suggest()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "apple.intelligence")
                            .foregroundStyle(.cyan)
                        Text("Suggest a schedule")
                            .font(.countdown(.body))
                        Spacer()
                        if isWorking {
                            ProgressView()
                        } else {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .foregroundStyle(.primary)
                    .fullWidthTapTarget(minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
                .disabled(isWorking)
                .accessibilityIdentifier("pinyata-reminder-suggest")
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.countdown(.caption))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func suggest() {
        isWorking = true
        errorMessage = nil
        let startedAt = Date()
        CountdownAnalytics.trackClick(
            "pinyata_reminder_suggestion_requested",
            value: event.category.rawValue
        )
        Task {
            do {
                suggestion = try await PinyataMagicService.shared.reminderSuggestion(for: event)
                if let suggestion {
                    CountdownAnalytics.trackPinyataReminderSuggestion(
                        suggestion,
                        durationMilliseconds: Self.elapsedMilliseconds(
                            since: startedAt
                        )
                    )
                }
                CountdownAnalytics.trackAutomatic(
                    "pinyata_reminder_suggestion_succeeded",
                    value: suggestion?.settings.cadence.rawValue
                )
            } catch {
                CountdownAnalytics.trackAutomatic(
                    "pinyata_reminder_generation_duration_ms",
                    value: String(Self.elapsedMilliseconds(since: startedAt))
                )
                CountdownAnalytics.trackCapture(
                    "pinyata_reminder_generation_error_detail",
                    value: String(describing: error)
                )
                CountdownAnalytics.trackError(
                    code: "pinyata-reminder-suggestion-failed",
                    component: "reminders"
                )
                errorMessage = (error as? LocalizedError)?.errorDescription
                    ?? PinyataMagicError.generationFailed.localizedDescription
            }
            isWorking = false
        }
    }

    private static func elapsedMilliseconds(since date: Date) -> Int {
        max(Int(Date().timeIntervalSince(date) * 1_000), 0)
    }

    private func reminderTime(_ settings: EventNotificationSettings) -> String {
        let date = Calendar.current.date(
            bySettingHour: settings.hour,
            minute: settings.minute,
            second: 0,
            of: .now
        ) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

private struct PinyataDraftCard: View {
    let draft: PinyataMagicDraft
    let isChangeDisabled: Bool
    let onChangeDetails: () -> Void
    let onChangeReminders: () -> Void

    private var event: CountdownEvent? { try? draft.event() }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: draft.category.systemImage)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(draft.theme.primaryColor)
                    .frame(width: 46, height: 46)
                    .background(draft.theme.primaryColor.opacity(0.12), in: .circle)
                VStack(alignment: .leading, spacing: 3) {
                    Text(draft.title)
                        .font(.countdown(.title3, weight: .bold))
                        .accessibilityIdentifier("pinyata-draft-title")
                    Text(draft.category.title)
                        .font(.countdown(.caption, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(18)

            Divider().padding(.leading, 18)

            if let event {
                if draft.category != .holiday {
                    previewRow(
                        "calendar",
                        event.targetDate.formatted(
                            date: .long,
                            time: event.includesTime ? .shortened : .omitted
                        )
                    )

                    if let endDate = event.endDate {
                        previewRow(
                            "calendar.badge.checkmark",
                            "Until \(endDate.formatted(date: .long, time: .omitted))"
                        )
                    }
                }

                if let route = event.travelDetails?.routeText {
                    previewRow("airplane", route)
                }

                previewRow(
                    event.notificationSettings?.isEnabled == true ? "bell.fill" : "bell.slash",
                    reminderSummary(event.notificationSettings ?? .off)
                )
            }

            VStack(spacing: 10) {
                Button(action: onChangeDetails) {
                    Label("Change details", systemImage: "pencil")
                        .font(.countdown(.subheadline, weight: .bold))
                        .fullWidthTapTarget(minHeight: 48)
                }
                .buttonStyle(.glass)
                .disabled(isChangeDisabled)
                .accessibilityIdentifier("pinyata-change-details")

                Button(action: onChangeReminders) {
                    Label("Change reminders", systemImage: "bell")
                        .font(.countdown(.subheadline, weight: .bold))
                        .fullWidthTapTarget(minHeight: 48)
                }
                .buttonStyle(.glass)
                .disabled(isChangeDisabled)
                .accessibilityIdentifier("pinyata-change-reminders")
            }
            .padding(16)
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private func previewRow(_ image: String, _ value: String) -> some View {
        HStack(spacing: 13) {
            Image(systemName: image)
                .foregroundStyle(.secondary)
                .frame(width: 24)
            Text(value)
                .font(.countdown(.body, weight: .medium))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
    }

    private func reminderSummary(
        _ settings: EventNotificationSettings
    ) -> String {
        guard settings.isEnabled else { return "Smart reminders off" }
        let time = Calendar.current.date(
            bySettingHour: settings.hour,
            minute: settings.minute,
            second: 0,
            of: .now
        )?.formatted(date: .omitted, time: .shortened) ?? "9:00"
        return "Smart reminders · \(settings.cadence.title) at \(time)"
    }
}

private struct PinyataReminderEditView: View {
    let event: CountdownEvent?
    let onSave: (EventNotificationSettings) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var settings: EventNotificationSettings

    init(
        draft: PinyataMagicDraft,
        onSave: @escaping (EventNotificationSettings) -> Void
    ) {
        event = try? draft.event()
        self.onSave = onSave
        _settings = State(initialValue: draft.notificationSettings)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CountdownGridBackdrop()
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        if PinyataMagicService.shared.availability == .available,
                           let event {
                            PinyataReminderSuggestionCard(
                                event: event,
                                settings: $settings
                            )
                        }

                        VStack(spacing: 0) {
                            ForEach(NotificationCadence.allCases, id: \.self) { cadence in
                                Button {
                                    settings.cadence = cadence
                                    CountdownAnalytics.trackCapture(
                                        "reminder_schedule_selected",
                                        value: cadence.rawValue
                                    )
                                } label: {
                                    HStack(spacing: 14) {
                                        Image(systemName: notificationIcon(for: cadence))
                                            .foregroundStyle(
                                                cadence == settings.cadence
                                                    ? Color.cyan
                                                    : Color.secondary
                                            )
                                            .frame(width: 24)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(cadence.title)
                                                .font(.countdown(.body, weight: .semibold))
                                            Text(cadence.detail)
                                                .font(.countdown(.caption))
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        if cadence == settings.cadence {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(.cyan)
                                        }
                                    }
                                    .foregroundStyle(.primary)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier(
                                    "pinyata-reminder-cadence-\(cadence.rawValue)"
                                )

                                if cadence != NotificationCadence.allCases.last {
                                    Divider().opacity(0.45).padding(.leading, 56)
                                }
                            }
                        }
                        .glassEffect(.regular, in: .rect(cornerRadius: 22))

                        if settings.cadence == .custom {
                            Stepper(
                                value: $settings.customIntervalDays,
                                in: 1...30
                            ) {
                                LabeledContent("Frequency") {
                                    Text(
                                        settings.customIntervalDays == 1
                                            ? "Every day"
                                            : "Every \(settings.customIntervalDays) days"
                                    )
                                    .fontWeight(.semibold)
                                }
                            }
                            .padding(18)
                            .glassEffect(.regular, in: .rect(cornerRadius: 20))
                            .onChange(of: settings.customIntervalDays) { _, value in
                                CountdownAnalytics.trackCapture(
                                    "pinyata_reminder_custom_interval_changed",
                                    value: String(value)
                                )
                            }
                        }

                        if settings.isEnabled {
                            DatePicker(
                                "Reminder time",
                                selection: reminderTime,
                                displayedComponents: .hourAndMinute
                            )
                            .font(.countdown(.body, weight: .medium))
                            .padding(18)
                            .glassEffect(.regular, in: .rect(cornerRadius: 20))
                        }

                        Label(
                            "Reminders are scheduled on this iPhone.",
                            systemImage: "apple.intelligence"
                        )
                        .font(.countdown(.footnote))
                        .foregroundStyle(.secondary)

                        Button {
                            CountdownAnalytics.trackClick(
                                "pinyata_reminders_saved",
                                value: settings.cadence.rawValue
                            )
                            CountdownAnalytics.trackAutomatic(
                                "pinyata_reminders_saved_time",
                                value: String(
                                    format: "%02d:%02d",
                                    settings.hour,
                                    settings.minute
                                )
                            )
                            CountdownAnalytics.trackAutomatic(
                                "pinyata_reminders_saved_interval_days",
                                value: String(settings.customIntervalDays)
                            )
                            CountdownAnalytics.trackCompletion(.remindersSaved)
                            onSave(settings)
                            dismiss()
                        } label: {
                            Text("Save reminders")
                                .font(.countdown(.body, weight: .bold))
                                .fullWidthTapTarget()
                        }
                        .buttonStyle(.glassProminent)
                        .tint(.pinyataPurple)
                        .controlSize(.large)
                        .accessibilityIdentifier("pinyata-reminders-save")
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        CountdownAnalytics.trackClick(
                            "pinyata_reminders_cancelled",
                            value: settings.cadence.rawValue
                        )
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Cancel")
                }
            }
        }
        .onAppear {
            CountdownAnalytics.trackAutomatic(
                "pinyata_reminders_opened",
                value: settings.cadence.rawValue
            )
        }
    }

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(
                bySettingHour: settings.hour,
                minute: settings.minute,
                second: 0,
                of: .now
            ) ?? .now
        } set: { date in
            let components = Calendar.current.dateComponents(
                [.hour, .minute],
                from: date
            )
            settings.hour = components.hour ?? 9
            settings.minute = components.minute ?? 0
            CountdownAnalytics.trackCapture(
                "pinyata_reminder_time_changed",
                value: String(
                    format: "%02d:%02d",
                    settings.hour,
                    settings.minute
                )
            )
        }
    }

    private func notificationIcon(for cadence: NotificationCadence) -> String {
        switch cadence {
        case .off: "bell.slash"
        case .milestones: "flag.checkered"
        case .weekly: "calendar.badge.clock"
        case .daily: "sun.max"
        case .custom: "slider.horizontal.3"
        }
    }
}

enum BookingTextExtractor {
    static func text(from data: Data) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = true

        let observations = try await request.perform(on: data)
        return observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }
}

private extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
