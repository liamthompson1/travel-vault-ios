import PhotosUI
import Observation
import SwiftUI
import UIKit

struct NewCountdownWizard: View {
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @AppStorage("holidayExtrasAccountEmail") private var savedHolidayExtrasAccountEmail = ""

    @State private var path: [WizardStep] = []
    @State private var category: EventCategory = .holiday
    @State private var title = ""
    @State private var targetDate = Calendar.current.date(byAdding: .day, value: 90, to: .now) ?? .now
    @State private var tripEndDate: Date?
    @State private var includesTime = false
    @State private var repeatsYearly = false
    @State private var theme: EventTheme = .ocean
    @State private var note = ""
    @State private var departureAirport: TravelAirport?
    @State private var travelDetails: TravelDetails?
    @State private var arrivalCity = ""
    @State private var destinationName = ""
    @State private var suggestedTitle = ""
    @State private var prefetchedFlights: [PublicFlight]?
    @State private var flightPrefetchKey: String?
    @State private var prefetchedReturnFlights: [PublicFlight]?
    @State private var returnFlightPrefetchKey: String?
    @State private var recentOutboundCodes: [String] = []
    @State private var recentReturnCodes: [String] = []
    @State private var isEditingHolidaySummary = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var isFeatured = false
    @State private var notificationSettings = EventNotificationSettings.off
    @State private var holidayExtrasEmail = ""
    @State private var errorMessage: String?
    @State private var didApplyUITestAccountRoute = false

    var body: some View {
        NavigationStack(path: $path) {
            OccasionStep { selectedCategory in
                configure(for: selectedCategory)
                Task { @MainActor in
                    await Task.yield()
                    push(selectedCategory == .holiday ? .airport : .essentials(selectedCategory))
                }
            }
            .wizardNavigation(title: "New countdown", close: dismiss.callAsFunction)
            .navigationDestination(for: WizardStep.self) { step in
                stepView(step)
                    .wizardNavigation(title: wizardNavigationTitle(for: step), close: dismiss.callAsFunction)
            }
        }
        .interactiveDismissDisabled()
        .task(id: selectedPhoto) {
            guard let selectedPhoto else { return }
            photoData = try? await selectedPhoto.loadTransferable(type: Data.self)
        }
        .onAppear {
            isFeatured = store.events.isEmpty
            RecentFlightSelectionStore.shared.configure(
                userKey: savedHolidayExtrasAccountEmail
            )
#if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-countdown-ui-test-account-screen"),
               !didApplyUITestAccountRoute {
                didApplyUITestAccountRoute = true
                configure(for: .holiday)
                title = "UI account trip"
                holidayExtrasEmail = ""
                path = [.holidayExtrasAccount]
            }
#endif
        }
        .alert("Something needs attention", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) { Button("OK") { errorMessage = nil } } message: {
            Text(errorMessage ?? "Please try again.")
        }
    }

    private func wizardNavigationTitle(for step: WizardStep) -> String {
        switch step {
        case .essentials(let stepCategory),
             .style(let stepCategory),
             .notifications(let stepCategory):
            stepCategory == .holiday ? "Adding a Trip" : "New countdown"
        case .occasionSummary(let event, _):
            event.category == .holiday ? "Adding a Trip" : "New countdown"
        default:
            "Adding a Trip"
        }
    }

    @ViewBuilder
    private func stepView(_ step: WizardStep) -> some View {
        switch step {
        case .essentials(let selectedCategory):
            OccasionEssentialsStep(
                category: selectedCategory,
                title: $title,
                targetDate: $targetDate,
                includesTime: $includesTime,
                repeatsYearly: $repeatsYearly,
                onCreate: { essentials in
                    apply(essentials)
                    push(.notifications(essentials.category))
                },
                onCustomise: { essentials in
                    apply(essentials)
                    push(.style(essentials.category))
                }
            )

        case .airport:
            DepartureAirportStep(
                onSelect: { airport in
                    selectDepartureAirport(airport)
                    advanceHoliday(to: .tripDepartureDate(airport))
                },
                onSkip: {
                    selectDepartureAirport(nil)
                    advanceHoliday(to: .tripDepartureDate(nil))
                }
            )

        case .details:
            CountdownDetailsStep(
                category: category,
                title: $title,
                note: $note
            ) {
                advanceHoliday(to: .style(.holiday))
            }

        case .tripDepartureDate(let airport):
            TripDepartureDateStep(
                airportName: airport?.displayName,
                targetDate: $targetDate,
                initialSelection: isEditingHolidaySummary ? targetDate : nil
            ) {
                let departureDate = selectTripDepartureDate($0)
                if let airport {
                    recentOutboundCodes = RecentFlightSelectionStore.shared.recentCodes(
                        origin: airport.code,
                        direction: TripFlightLeg.outbound.recentDirection
                    )
                    advanceHoliday(to: .flight(
                        airport,
                        departureDate: departureDate,
                        returnDate: nil
                    ))
                } else {
                    advanceHoliday(to: .tripReturnDate(departureDate))
                }
            }

        case .tripReturnDate(let departureDate):
            TripReturnDateStep(
                departureDate: departureDate,
                returnDate: $tripEndDate
            ) { date in
                tripEndDate = date
                if finishHolidaySummaryEdit() { return }
                if let departureAirport,
                   let date,
                   let originCode = travelDetails?.arrivalAirport,
                   !originCode.isEmpty {
                    prefetchReturnFlights(
                        on: date,
                        origin: originCode,
                        destination: departureAirport.code
                    )
                    recentReturnCodes = RecentFlightSelectionStore.shared.recentCodes(
                        origin: originCode,
                        direction: TripFlightLeg.return.recentDirection
                    )
                    push(.returnFlight(
                        departureAirport,
                        originCode: originCode,
                        returnDate: date,
                        outboundFlightSummary: travelDetails.map {
                            "\($0.airline) \($0.flightNumber)"
                        }
                    ))
                } else {
                    updateSuggestedTitle(using: destinationName)
                    push(.notifications(.holiday))
                }
            }

        case .flight(let airport, let departureDate, let returnDate):
            FlightLookupStep(
                leg: .outbound,
                originCode: airport.code,
                destinationCode: nil,
                date: departureDate,
                tripReturnDate: returnDate,
                outboundFlightSummary: nil,
                preferredCarrier: nil,
                prefetchedFlights: $prefetchedFlights,
                recentCodes: recentOutboundCodes,
                onRemoveRecent: { code in
                    RecentFlightSelectionStore.shared.remove(
                        code: code,
                        origin: airport.code,
                        direction: TripFlightLeg.outbound.recentDirection
                    )
                    recentOutboundCodes = RecentFlightSelectionStore.shared.recentCodes(
                        origin: airport.code,
                        direction: TripFlightLeg.outbound.recentDirection
                    )
                },
                onClearRecents: {
                    RecentFlightSelectionStore.shared.clear(
                        origin: airport.code,
                        direction: TripFlightLeg.outbound.recentDirection
                    )
                    recentOutboundCodes = []
                },
                onSelect: { flight in
                    applyOutboundFlight(flight)
                    RecentFlightSelectionStore.shared.record(
                        code: flight.displayNumber,
                        origin: airport.code,
                        direction: TripFlightLeg.outbound.recentDirection
                    )
                    advanceHoliday(to: .tripReturnDate(departureDate))
                },
                onSkip: {
                    clearSelectedFlight()
                    advanceHoliday(to: .tripReturnDate(departureDate))
                }
            )

        case .returnFlight(let airport, let originCode, let returnDate, let outboundFlightSummary):
            FlightLookupStep(
                leg: .return,
                originCode: originCode,
                destinationCode: airport.code,
                date: returnDate,
                tripReturnDate: nil,
                outboundFlightSummary: outboundFlightSummary,
                preferredCarrier: travelDetails?.airline,
                prefetchedFlights: $prefetchedReturnFlights,
                recentCodes: recentReturnCodes,
                onRemoveRecent: { code in
                    RecentFlightSelectionStore.shared.remove(
                        code: code,
                        origin: originCode,
                        direction: TripFlightLeg.return.recentDirection
                    )
                    recentReturnCodes = RecentFlightSelectionStore.shared.recentCodes(
                        origin: originCode,
                        direction: TripFlightLeg.return.recentDirection
                    )
                },
                onClearRecents: {
                    RecentFlightSelectionStore.shared.clear(
                        origin: originCode,
                        direction: TripFlightLeg.return.recentDirection
                    )
                    recentReturnCodes = []
                },
                onSelect: { flight in
                    applyReturnFlight(flight)
                    RecentFlightSelectionStore.shared.record(
                        code: flight.displayNumber,
                        origin: originCode,
                        direction: TripFlightLeg.return.recentDirection
                    )
                    advanceHoliday(to: .notifications(.holiday))
                },
                onSkip: {
                    clearReturnFlight()
                    advanceHoliday(to: .notifications(.holiday))
                }
            )

        case .destination:
            DestinationLookupStep(
                airport: travelDetails?.arrivalAirport ?? "",
                arrivalCity: arrivalCity,
                destination: $destinationName
            ) {
                let destination = destinationName.trimmingCharacters(in: .whitespacesAndNewlines)
                applyDestination(destination)
                updateSuggestedTitle(using: destination.isEmpty ? arrivalCity : destination)
                advanceHoliday(to: .holidaySummary(HolidaySummaryState(
                    event: makeDraftEvent(for: .holiday),
                    departureAirport: departureAirport
                )))
            }

        case .style(let styleCategory):
            CountdownStyleStep(
                theme: $theme,
                selectedPhoto: $selectedPhoto,
                photoData: photoData,
                isFeatured: $isFeatured
            ) {
                category = styleCategory
                if styleCategory == .holiday {
                    advanceHoliday(to: .notifications(.holiday))
                } else {
                    push(.notifications(styleCategory))
                }
            }

        case .notifications(let notificationCategory):
            CountdownNotificationStep(settings: $notificationSettings) {
                Task { await prepareNotifications(for: notificationCategory) }
            }

        case .holidaySummary(let summary):
            HolidayTripSummaryStep(
                event: summary.event,
                departureAirport: summary.departureAirport,
                onEdit: beginHolidaySummaryEdit
            ) {
                push(.holidayExtrasAccount)
            }

        case .occasionSummary(let event, let imageData):
            CountdownSummaryStep(
                event: event,
                imageData: imageData,
                buttonTitle: "Start countdown"
            ) {
                save(event, imageData: imageData)
            }

        case .holidayExtrasAccount:
            HolidayExtrasAccountStep(
                email: $holidayExtrasEmail,
                onBegin: beginHolidayCountdown,
                onRequestCode: requestHolidayExtrasCode,
                onVerifyCode: verifyHolidayExtrasCode,
                onPassword: signInHolidayExtrasWithPassword
            )
        }
    }

    private var draftEvent: CountdownEvent {
        makeDraftEvent(for: category)
    }

    private func makeDraftEvent(for eventCategory: EventCategory) -> CountdownEvent {
        CountdownEvent(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? defaultTitle : title,
            targetDate: includesTime ? targetDate : Calendar.current.startOfDay(for: targetDate),
            endDate: tripEndDate.map { Calendar.current.startOfDay(for: $0) },
            includesTime: includesTime,
            category: eventCategory,
            theme: theme,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            isFeatured: isFeatured,
            recurrence: eventCategory == .birthday || repeatsYearly ? .yearly : nil,
            travelDetails: eventCategory == .holiday ? travelDetails : nil,
            notificationSettings: notificationSettings
        )
    }

    private var defaultTitle: String {
        category == .holiday ? defaultHolidayTitle : "My \(category.title.lowercased())"
    }

    private func configure(for selectedCategory: EventCategory) {
        category = selectedCategory
        title = ""
        note = ""
        tripEndDate = nil
        includesTime = false
        repeatsYearly = selectedCategory == .birthday
        theme = selectedCategory.defaultCreationTheme
        departureAirport = nil
        travelDetails = nil
        arrivalCity = ""
        destinationName = ""
        suggestedTitle = ""
        prefetchedFlights = nil
        flightPrefetchKey = nil
        prefetchedReturnFlights = nil
        returnFlightPrefetchKey = nil
        recentOutboundCodes = []
        recentReturnCodes = []
        isEditingHolidaySummary = false
        selectedPhoto = nil
        photoData = nil
        notificationSettings = .off
        holidayExtrasEmail = selectedCategory == .holiday ? savedHolidayExtrasAccountEmail : ""
        RecentFlightSelectionStore.shared.configure(
            userKey: selectedCategory == .holiday ? savedHolidayExtrasAccountEmail : nil
        )
        targetDate = selectedCategory.defaultCreationDate
    }

    private func apply(_ essentials: OccasionEssentials) {
        category = essentials.category
        title = essentials.title
        targetDate = essentials.targetDate
        includesTime = essentials.includesTime
        repeatsYearly = essentials.repeatsYearly
        theme = essentials.category.defaultCreationTheme
    }

    private var defaultHolidayTitle: String {
        let place = destinationName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = place.isEmpty ? arrivalCity : place
        return fallback.isEmpty ? "My holiday" : "\(fallback) holiday"
    }

    private func applyOutboundFlight(_ flight: PublicFlight) {
        let existingDestination = travelDetails?.finalDestination
        if let date = flight.departureDateValue {
            targetDate = date
            includesTime = true
        }
        arrivalCity = flight.arrival.city
        travelDetails = TravelDetails(
            departureAirport: flight.departure.airportIATA,
            arrivalAirport: flight.arrival.airportIATA,
            airline: flight.flight.carrier.name,
            flightNumber: flight.displayNumber,
            finalDestination: existingDestination,
            flightReference: flight.flight.reference
        )
        updateSuggestedTitle(using: flight.arrival.city)
    }

    private func selectDepartureAirport(_ airport: TravelAirport?) {
        guard airport != departureAirport else { return }
        departureAirport = airport
        clearSelectedFlight()
        prefetchedFlights = nil
        flightPrefetchKey = nil
        prefetchedReturnFlights = nil
        returnFlightPrefetchKey = nil
    }

    @discardableResult
    private func selectTripDepartureDate(_ date: Date) -> Date {
        let day = Calendar.current.startOfDay(for: date)
        if Calendar.current.startOfDay(for: targetDate) != day {
            clearSelectedFlight()
            prefetchedFlights = nil
            flightPrefetchKey = nil
            prefetchedReturnFlights = nil
            returnFlightPrefetchKey = nil
        }
        targetDate = day
        includesTime = false
        if let tripEndDate, tripEndDate <= day {
            self.tripEndDate = nil
        }
        prefetchFlights()
        return day
    }

    private func clearSelectedFlight() {
        if let departureAirport {
            travelDetails = TravelDetails(
                departureAirport: departureAirport.code,
                arrivalAirport: "",
                airline: "",
                flightNumber: "",
                finalDestination: nil
            )
        } else {
            travelDetails = nil
        }
        arrivalCity = ""
        destinationName = ""
        if title == suggestedTitle {
            title = ""
        }
        suggestedTitle = ""
    }

    private func applyReturnFlight(_ flight: PublicFlight) {
        travelDetails?.returnAirline = flight.flight.carrier.name
        travelDetails?.returnFlightNumber = flight.displayNumber
        travelDetails?.inboundFlightReference = flight.flight.reference
    }

    private func clearReturnFlight() {
        travelDetails?.returnAirline = nil
        travelDetails?.returnFlightNumber = nil
        travelDetails?.inboundFlightReference = nil
    }

    private func applyDestination(_ destination: String) {
        let value = destination.isEmpty ? nil : destination
        if travelDetails == nil, value != nil {
            travelDetails = TravelDetails(
                departureAirport: departureAirport?.code ?? "",
                arrivalAirport: "",
                airline: "",
                flightNumber: "",
                finalDestination: value
            )
        } else {
            travelDetails?.finalDestination = value
        }
    }

    private func updateSuggestedTitle(using place: String) {
        let trimmed = place.trimmingCharacters(in: .whitespacesAndNewlines)
        let suggestion = trimmed.isEmpty ? "My holiday" : "\(trimmed) holiday"
        if title.isEmpty || title == suggestedTitle {
            title = suggestion
        }
        suggestedTitle = suggestion
    }

    private func prefetchFlights() {
        guard let departureAirport else { return }
        let day = Calendar.current.startOfDay(for: targetDate)
        let key = "\(departureAirport.code)-\(day.timeIntervalSinceReferenceDate)"
        guard flightPrefetchKey != key else { return }
        flightPrefetchKey = key
        prefetchedFlights = nil

        Task {
            let flights = try? await PublicTravelAPI.shared.searchFlights(
                origin: departureAirport.code,
                departureDate: day
            )
            guard flightPrefetchKey == key else { return }
            prefetchedFlights = flights ?? []
        }
    }

    private func prefetchReturnFlights(
        on returnDate: Date,
        origin: String,
        destination: String
    ) {
        guard !origin.isEmpty, !destination.isEmpty else { return }
        let day = Calendar.current.startOfDay(for: returnDate)
        let key = "\(origin)-\(destination)-\(day.timeIntervalSinceReferenceDate)"
        guard returnFlightPrefetchKey != key else { return }
        returnFlightPrefetchKey = key
        prefetchedReturnFlights = nil

        Task {
            let flights = try? await PublicTravelAPI.shared.searchFlights(
                origin: origin,
                destination: destination,
                departureDate: day
            )
            guard returnFlightPrefetchKey == key else { return }
            prefetchedReturnFlights = flights ?? []
        }
    }

    private func beginHolidaySummaryEdit(_ step: WizardStep) {
        isEditingHolidaySummary = true
        push(step)
    }

    private func advanceHoliday(to step: WizardStep) {
        if !finishHolidaySummaryEdit() {
            push(step)
        }
    }

    @discardableResult
    private func finishHolidaySummaryEdit() -> Bool {
        guard isEditingHolidaySummary else { return false }
        isEditingHolidaySummary = false
        if !path.isEmpty { path.removeLast() }
        refreshHolidaySummarySnapshot()
        return true
    }

    private func refreshHolidaySummarySnapshot() {
        guard !path.isEmpty,
              case .holidaySummary(let summary) = path[path.count - 1] else { return }
        summary.event = makeDraftEvent(for: .holiday)
        summary.departureAirport = departureAirport
    }

    private func push(_ step: WizardStep) {
        path.append(step)
    }

    private func save() {
        do {
            try store.save(draftEvent, newImageData: photoData)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save(_ event: CountdownEvent, imageData: Data?) {
        do {
            try store.save(event, newImageData: imageData)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func beginHolidayCountdown(email: String) async throws -> HolidayExtrasAccountOutcome {
        let email = HolidayExtrasAccountService.normalized(email)
        if let idToken = await HolidayExtrasAuthSession.shared.idToken(for: email) {
            try await finishHolidayCountdown(email: email, idToken: idToken)
            return .completed
        }

        switch try await HolidayExtrasAccountService.shared.createOrConnect(email: email) {
        case .created(let firebaseCustomToken):
            let idToken = try await HolidayExtrasAuthSession.shared.signIn(
                email: email,
                firebaseCustomToken: firebaseCustomToken
            )
            try await finishHolidayCountdown(email: email, idToken: idToken)
            return .completed

        case .existing(let otpAlreadyRequested):
            if otpAlreadyRequested {
                return .verificationRequired(phoneEnding: nil)
            }
            do {
                let phoneEnding = try await HolidayExtrasAccountService.shared.requestOTP(email: email)
                return .verificationRequired(phoneEnding: phoneEnding)
            } catch HolidayExtrasAccountError.verificationUnavailable {
                return .passwordRequired
            }
        }
    }

    @MainActor
    private func requestHolidayExtrasCode(email: String) async throws -> HolidayExtrasAccountOutcome {
        do {
            let phoneEnding = try await HolidayExtrasAccountService.shared.requestOTP(email: email)
            return .verificationRequired(phoneEnding: phoneEnding)
        } catch HolidayExtrasAccountError.verificationUnavailable {
            return .passwordRequired
        }
    }

    private func verifyHolidayExtrasCode(email: String, code: String) async throws {
        let firebaseCustomToken = try await HolidayExtrasAccountService.shared.verifyOTP(
            email: email,
            code: code
        )
        let idToken = try await HolidayExtrasAuthSession.shared.signIn(
            email: email,
            firebaseCustomToken: firebaseCustomToken
        )
        try await finishHolidayCountdown(email: email, idToken: idToken)
    }

    private func signInHolidayExtrasWithPassword(email: String, password: String) async throws {
        let firebaseCustomToken = try await HolidayExtrasAccountService.shared.signInWithPassword(
            email: email,
            password: password
        )
        let idToken = try await HolidayExtrasAuthSession.shared.signIn(
            email: email,
            firebaseCustomToken: firebaseCustomToken
        )
        try await finishHolidayCountdown(email: email, idToken: idToken)
    }

    private func finishHolidayCountdown(email: String, idToken: String) async throws {
        var event = draftEvent
        event.holidayExtrasTripID = try await HolidayExtrasAccountService.shared.createTrip(
            for: event,
            idToken: idToken
        )
        try store.save(event, newImageData: photoData)
        savedHolidayExtrasAccountEmail = email
        dismiss()
    }

    @MainActor
    private func prepareNotifications(for selectedCategory: EventCategory) async {
        category = selectedCategory
        if notificationSettings.isEnabled {
            let granted = await LocalNotificationService.shared.requestAuthorization()
            if !granted {
                notificationSettings = .off
                errorMessage = "Notifications are disabled. You can enable them in Settings and choose a reminder schedule when editing the countdown."
            }
        }
        if selectedCategory == .holiday, finishHolidaySummaryEdit() {
            return
        }
        if selectedCategory == .holiday {
            push(.holidaySummary(HolidaySummaryState(
                event: makeDraftEvent(for: .holiday),
                departureAirport: departureAirport
            )))
        } else {
            push(.occasionSummary(makeDraftEvent(for: selectedCategory), photoData))
        }
    }
}

private enum WizardStep: Hashable {
    case essentials(EventCategory)
    case airport
    case details
    case tripDepartureDate(TravelAirport?)
    case tripReturnDate(Date)
    case flight(TravelAirport, departureDate: Date, returnDate: Date?)
    case returnFlight(
        TravelAirport,
        originCode: String,
        returnDate: Date,
        outboundFlightSummary: String?
    )
    case destination
    case style(EventCategory)
    case notifications(EventCategory)
    case holidaySummary(HolidaySummaryState)
    case occasionSummary(CountdownEvent, Data?)
    case holidayExtrasAccount
}

@Observable
private final class HolidaySummaryState: Hashable {
    var event: CountdownEvent
    var departureAirport: TravelAirport?

    init(event: CountdownEvent, departureAirport: TravelAirport?) {
        self.event = event
        self.departureAirport = departureAirport
    }

    static func == (lhs: HolidaySummaryState, rhs: HolidaySummaryState) -> Bool {
        lhs === rhs
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(self))
    }
}

private extension EventCategory {
    var defaultCreationTheme: EventTheme {
        switch self {
        case .holiday: .ocean
        case .birthday: .celebration
        case .wedding: .sunset
        case .festival: .violet
        case .milestone: .lagoon
        case .other: .forest
        }
    }

    var defaultCreationDate: Date {
        let days: Int = switch self {
        case .holiday, .festival: 90
        case .birthday, .milestone, .other: 30
        case .wedding: 180
        }
        let date = Calendar.current.date(byAdding: .day, value: days, to: .now) ?? .now
        return Calendar.current.startOfDay(for: date)
    }

    var essentialsTitle: String {
        switch self {
        case .birthday: "Whose birthday is it?"
        case .wedding: "Whose big day is it?"
        case .festival: "Which festival?"
        case .milestone: "What are you working towards?"
        case .other: "What are you counting down to?"
        case .holiday: "Name your getaway"
        }
    }

    var essentialsSubtitle: String {
        switch self {
        case .birthday: "Add a name and the next birthday date. Birthdays repeat every year automatically."
        case .wedding: "Add the couple’s names and the date of the wedding."
        case .festival: "Add the festival name and the date it begins."
        case .milestone: "Name your goal and choose the date you want to reach it."
        case .other: "Give it a name and choose when the countdown reaches zero."
        case .holiday: "Give your trip a name."
        }
    }

    var namePlaceholder: String {
        switch self {
        case .birthday: "Jamie"
        case .wedding: "Alex & Sam"
        case .festival: "Glastonbury"
        case .milestone: "Marathon day"
        case .other: "The big day"
        case .holiday: "Mallorca holiday"
        }
    }

    var datePrompt: String {
        switch self {
        case .birthday: "NEXT BIRTHDAY"
        case .wedding: "WEDDING DATE"
        case .festival: "START DATE"
        case .milestone: "TARGET DATE"
        case .other, .holiday: "DATE"
        }
    }

    var supportsSpecificTime: Bool {
        self != .birthday && self != .holiday
    }

    var recurrencePrompt: String? {
        switch self {
        case .wedding: "Repeat every year as an anniversary"
        case .festival, .other: "Repeat every year"
        case .holiday, .birthday, .milestone: nil
        }
    }

}

private extension View {
    func wizardNavigation(title: String, close: @escaping () -> Void) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Close")
                }
            }
    }

    func wizardScreenContent() -> some View {
        padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 28)
            .containerRelativeFrame(.horizontal)
    }

    func wizardFooter<Footer: View>(
        @ViewBuilder content: () -> Footer
    ) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                content()
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 28)
            .padding(.top, 12)
            .padding(.bottom, 10)
            .background(.regularMaterial)
        }
    }
}

private struct WizardHeader: View {
    var eyebrow: String? = nil
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let eyebrow, !eyebrow.isEmpty {
                Text(eyebrow.uppercased())
                    .font(.countdown(.caption, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(.secondary)
            }
            Text(title)
                .font(.countdown(.title2, weight: .bold))
                .tracking(-0.3)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            Text(subtitle)
                .font(.countdown(.subheadline))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct OccasionStep: View {
    let onSelect: (EventCategory) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                WizardHeader(
                    eyebrow: "Step 1",
                    title: "What are you looking forward to?",
                    subtitle: "Choose a type. Holidays can include flights, destinations, and return dates."
                )

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(EventCategory.allCases, id: \.self) { category in
                        Button { onSelect(category) } label: {
                            VStack(alignment: .leading, spacing: 18) {
                                Image(systemName: category.systemImage)
                                    .font(.system(size: 25, weight: .semibold))
                                Text(category.title)
                                    .font(.countdown(.body, weight: .semibold))
                            }
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, minHeight: 94, alignment: .leading)
                            .padding(18)
                            .contentShape(Rectangle())
                            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
    }
}

private struct DepartureAirportStep: View {
    let onSelect: (TravelAirport) -> Void
    let onSkip: () -> Void
    @State private var searchText = ""

    private var airports: [TravelAirport] {
        guard !searchText.isEmpty else { return TravelAirport.all }
        return TravelAirport.all.filter {
            $0.code.localizedCaseInsensitiveContains(searchText)
                || $0.name.localizedCaseInsensitiveContains(searchText)
                || $0.city.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                WizardHeader(
                    title: "Where are you flying from?",
                    subtitle: "Pick your departure airport"
                )

                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Airport or city", text: $searchText)
                }
                .padding(.horizontal, 17)
                .frame(height: 50)
                .glassEffect(.regular, in: .capsule)

                LazyVStack(spacing: 0) {
                    ForEach(Array(airports.enumerated()), id: \.element.id) { index, airport in
                        Button { onSelect(airport) } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(airport.name)
                                        .font(.countdown(.body))
                                    if airport.city != airport.name {
                                        Text(airport.city)
                                            .font(.countdown(size: 14))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text(airport.code)
                                    .font(.countdown(size: 14, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 14)
                            .fullWidthTapTarget(minHeight: 64, alignment: .leading)
                        }
                        .buttonStyle(.plain)

                        if index < airports.count - 1 {
                            Divider()
                                .opacity(0.15)
                                .padding(.horizontal, 20)
                        }
                    }
                }
                .glassEffect(.regular, in: .rect(cornerRadius: 20))

            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .wizardFooter {
            Button(action: onSkip) {
                Text("I’m not flying")
                    .font(.countdown(.body, weight: .semibold))
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .accessibilityHint("Continue without adding flight details")
        }
    }
}

private struct TripDepartureDateStep: View {
    let airportName: String?
    @Binding var targetDate: Date
    let initialSelection: Date?
    let onContinue: (Date) -> Void

    @State private var selectedDate: Date?
    @State private var isPicked = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                WizardHeader(
                    title: departureTitle,
                    subtitle: "Pick your departure date"
                )

                HStack(spacing: 10) {
                    quickDateButton("Tomorrow", days: 1)
                    quickDateButton("1 week", days: 7)
                    quickDateButton("30 days", days: 30)
                }

                if let selectedDate {
                    TripSelectedDatePill(date: selectedDate)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }

                TripCalendarPicker(
                    selectedDate: selectedDate,
                    minimumDate: Calendar.current.startOfDay(for: .now),
                    isDisabled: isPicked,
                    onSelect: pick
                )
            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: isPicked)
        .onAppear {
            selectedDate = initialSelection
            isPicked = false
        }
    }

    private var departureTitle: String {
        guard let airportName else { return "When does your trip start?" }
        return "When are you flying from \(airportName)?"
    }

    private func quickDateButton(_ label: String, days: Int) -> some View {
        Button {
            let date = Calendar.current.date(byAdding: .day, value: days, to: .now) ?? targetDate
            pick(date)
        } label: {
            Text(label)
                .font(.countdown(.subheadline, weight: .medium))
                .padding(.horizontal, 14)
                .fullWidthTapTarget(minHeight: 42)
                .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .disabled(isPicked)
    }

    private func pick(_ date: Date) {
        guard !isPicked else { return }
        let day = Calendar.current.startOfDay(for: date)
        selectedDate = day
        targetDate = day
        isPicked = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(550))
            guard !Task.isCancelled else { return }
            onContinue(day)
        }
    }
}

private struct TripReturnDateStep: View {
    let departureDate: Date
    @Binding var returnDate: Date?
    let onContinue: (Date?) -> Void

    @State private var selectedDate: Date?
    @State private var isPicked = false

    private var minimumDate: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: departureDate) ?? departureDate
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                WizardHeader(
                    title: "When are you coming back?",
                    subtitle: "You leave \(departureDate.formatted(date: .abbreviated, time: .omitted)) — pick your return date"
                )

                HStack(spacing: 10) {
                    quickDateButton("3 nights", days: 3)
                    quickDateButton("7 nights", days: 7)
                    quickDateButton("14 nights", days: 14)
                }

                if let selectedDate {
                    TripSelectedDatePill(date: selectedDate)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }

                TripCalendarPicker(
                    selectedDate: selectedDate,
                    minimumDate: minimumDate,
                    isDisabled: isPicked,
                    onSelect: pick
                )

                Button {
                    guard !isPicked else { return }
                    isPicked = true
                    returnDate = nil
                    onContinue(nil)
                } label: {
                    Text("I don’t know yet")
                        .font(.countdown(.subheadline, weight: .semibold))
                        .fullWidthTapTarget(minHeight: 48)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: isPicked)
        .onAppear {
            selectedDate = returnDate
            isPicked = false
        }
    }

    private func quickDate(days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: departureDate) ?? minimumDate
    }

    private func quickDateButton(_ label: String, days: Int) -> some View {
        Button {
            pick(quickDate(days: days))
        } label: {
            Text(label)
                .font(.countdown(.subheadline, weight: .medium))
                .padding(.horizontal, 14)
                .fullWidthTapTarget(minHeight: 42)
                .glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .disabled(isPicked)
    }

    private func pick(_ date: Date) {
        guard !isPicked else { return }
        let day = Calendar.current.startOfDay(for: date)
        selectedDate = day
        returnDate = day
        isPicked = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(550))
            guard !Task.isCancelled else { return }
            onContinue(day)
        }
    }
}

private struct TripSelectedDatePill: View {
    let date: Date

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.system(size: 17, weight: .semibold))
            Text(date.formatted(date: .long, time: .omitted))
                .font(.countdown(.subheadline, weight: .semibold))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .capsule)
    }
}

private struct TripCalendarPicker: UIViewRepresentable {
    let selectedDate: Date?
    let minimumDate: Date
    let isDisabled: Bool
    let onSelect: (Date) -> Void

    func makeUIView(context: Context) -> UICalendarView {
        let view = UICalendarView()
        view.calendar = .current
        view.locale = .current
        view.tintColor = .systemBlue
        view.availableDateRange = DateInterval(start: minimumDate, end: .distantFuture)
        view.selectionBehavior = UICalendarSelectionSingleDate(delegate: context.coordinator)
        return view
    }

    func updateUIView(_ view: UICalendarView, context: Context) {
        context.coordinator.parent = self
        guard let selection = view.selectionBehavior as? UICalendarSelectionSingleDate else { return }
        let components = selectedDate.map {
            Calendar.current.dateComponents([.year, .month, .day], from: $0)
        }
        if selection.selectedDate != components {
            selection.setSelected(components, animated: false)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UICalendarSelectionSingleDateDelegate {
        var parent: TripCalendarPicker

        init(_ parent: TripCalendarPicker) {
            self.parent = parent
        }

        func dateSelection(
            _ selection: UICalendarSelectionSingleDate,
            didSelectDate components: DateComponents?
        ) {
            guard !parent.isDisabled else { return }
            if let components, let date = Calendar.current.date(from: components) {
                parent.onSelect(date)
            } else if let selectedDate = parent.selectedDate {
                let components = Calendar.current.dateComponents(
                    [.year, .month, .day],
                    from: selectedDate
                )
                selection.setSelected(components, animated: false)
                parent.onSelect(selectedDate)
            }
        }

        func dateSelection(
            _ selection: UICalendarSelectionSingleDate,
            canSelectDate components: DateComponents?
        ) -> Bool {
            guard let components,
                  let date = Calendar.current.date(from: components) else { return false }
            return !parent.isDisabled && date >= parent.minimumDate
        }
    }
}

private struct CountdownDetailsStep: View {
    let category: EventCategory
    @Binding var title: String
    @Binding var note: String
    let onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                WizardHeader(
                    eyebrow: category == .holiday ? nil : category.title,
                    title: category == .holiday ? "What shall we call this trip?" : "What should we call it?",
                    subtitle: category == .holiday
                        ? "You can always change it later."
                        : "This name appears on your home screen, widget, and shared images."
                )

                VStack(alignment: .leading, spacing: 10) {
                    Text("NAME").font(.countdown(.caption, weight: .bold)).foregroundStyle(.secondary)
                    TextField(category == .holiday ? "Mallorca holiday" : "The big day", text: $title)
                        .font(.countdown(.title3, weight: .semibold))
                        .padding(18)
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("OPTIONAL NOTE").font(.countdown(.caption, weight: .bold)).foregroundStyle(.secondary)
                    TextField("Add a note", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                        .padding(18)
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                }

            }
            .wizardScreenContent()
        }
        .scrollDismissesKeyboard(.interactively)
        .wizardFooter {
            Button(action: onContinue) {
                Text("Continue")
                    .font(.countdown(.body, weight: .semibold))
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

private struct OccasionEssentials {
    let category: EventCategory
    let title: String
    let targetDate: Date
    let includesTime: Bool
    let repeatsYearly: Bool
}

private struct OccasionEssentialsStep: View {
    let category: EventCategory
    @Binding var title: String
    @Binding var targetDate: Date
    @Binding var includesTime: Bool
    @Binding var repeatsYearly: Bool
    let onCreate: (OccasionEssentials) -> Void
    let onCustomise: (OccasionEssentials) -> Void

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var essentials: OccasionEssentials {
        OccasionEssentials(
            category: category,
            title: trimmedTitle,
            targetDate: targetDate,
            includesTime: includesTime,
            repeatsYearly: repeatsYearly
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                WizardHeader(
                    eyebrow: category.title,
                    title: category.essentialsTitle,
                    subtitle: category.essentialsSubtitle
                )

                VStack(alignment: .leading, spacing: 10) {
                    Text("NAME")
                        .font(.countdown(.caption, weight: .bold))
                        .foregroundStyle(.secondary)
                    TextField(category.namePlaceholder, text: $title)
                        .textInputAutocapitalization(.words)
                        .font(.countdown(.title3, weight: .semibold))
                        .padding(18)
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                        .accessibilityIdentifier("occasion-name-field")
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(category.datePrompt)
                        .font(.countdown(.caption, weight: .bold))
                        .foregroundStyle(.secondary)
                    HStack {
                        Text("Choose date")
                            .font(.countdown(.body, weight: .medium))
                        Spacer()
                        DatePicker(
                            category.datePrompt.capitalized,
                            selection: $targetDate,
                            in: Calendar.current.startOfDay(for: .now)...,
                            displayedComponents: .date
                        )
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .accessibilityIdentifier("occasion-date-picker")
                    }
                    .padding(18)
                    .glassEffect(.regular, in: .rect(cornerRadius: 24))
                }

                if category == .birthday {
                    Label(
                        "Repeats every year · counts down to midday",
                        systemImage: "arrow.trianglehead.2.clockwise.rotate.90"
                    )
                    .font(.countdown(.subheadline, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.clear, in: .rect(cornerRadius: 18))
                }

                if category.supportsSpecificTime {
                    VStack(spacing: 14) {
                        Toggle(isOn: $includesTime) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Count down to a specific time")
                                Text("Off counts down to midday")
                                    .font(.countdown(.caption))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.countdown(.body, weight: .medium))
                        .accessibilityLabel("Count down to a specific time")

                        if includesTime {
                            DatePicker(
                                "Time",
                                selection: $targetDate,
                                displayedComponents: .hourAndMinute
                            )
                            .datePickerStyle(.compact)
                        }
                    }
                    .padding(18)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
                }

                if let recurrencePrompt = category.recurrencePrompt {
                    Toggle(isOn: $repeatsYearly) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(recurrencePrompt)
                            Text("Off creates a one-off countdown")
                                .font(.countdown(.caption))
                                .foregroundStyle(.secondary)
                        }
                    }
                        .font(.countdown(.body, weight: .medium))
                        .padding(18)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20))
                        .accessibilityLabel(recurrencePrompt)
                }

            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .wizardFooter {
            Button { onCreate(essentials) } label: {
                Text("Continue")
                    .font(.countdown(.body, weight: .semibold))
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(trimmedTitle.isEmpty)
            .accessibilityIdentifier("create-countdown")

            Button { onCustomise(essentials) } label: {
                Text("Add a photo first")
                    .font(.countdown(.subheadline, weight: .semibold))
                    .fullWidthTapTarget(minHeight: 44)
            }
            .buttonStyle(.plain)
            .disabled(trimmedTitle.isEmpty)
        }
    }
}

private enum TripFlightLeg: Equatable {
    case outbound
    case `return`

    var title: String {
        switch self {
        case .outbound: "Choose your outbound flight"
        case .return: "Now choose your return flight"
        }
    }

    var loadingTitle: String {
        switch self {
        case .outbound: "Finding flights…"
        case .return: "Finding return flights…"
        }
    }

    var skipTitle: String {
        switch self {
        case .outbound: "Skip outbound flight"
        case .return: "Skip return flight"
        }
    }

    var recentDirection: String {
        switch self {
        case .outbound: "outbound"
        case .return: "return"
        }
    }
}

private struct FlightLookupStep: View {
    let leg: TripFlightLeg
    let originCode: String
    let destinationCode: String?
    let date: Date
    let tripReturnDate: Date?
    let outboundFlightSummary: String?
    let preferredCarrier: String?
    @Binding var prefetchedFlights: [PublicFlight]?
    let recentCodes: [String]
    let onRemoveRecent: (String) -> Void
    let onClearRecents: () -> Void
    let onSelect: (PublicFlight) -> Void
    let onSkip: () -> Void

    @State private var flights: [PublicFlight] = []
    @State private var searchText = ""
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedFlight: PublicFlight?
    @State private var isPicked = false

    private var filteredFlights: [PublicFlight] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return flights }
        return flights.filter {
            $0.departure.city.localizedCaseInsensitiveContains(query)
                || $0.departure.airportIATA.localizedCaseInsensitiveContains(query)
                || ($0.departure.airportName?.localizedCaseInsensitiveContains(query) == true)
                || $0.arrival.city.localizedCaseInsensitiveContains(query)
                || $0.arrival.airportIATA.localizedCaseInsensitiveContains(query)
                || ($0.arrival.airportName?.localizedCaseInsensitiveContains(query) == true)
                || $0.flight.carrier.name.localizedCaseInsensitiveContains(query)
                || $0.displayNumber.localizedCaseInsensitiveContains(query)
                || ($0.flight.codeshares?.contains {
                    $0.code.localizedCaseInsensitiveContains(query)
                        || $0.airlineName.localizedCaseInsensitiveContains(query)
                } == true)
        }
    }

    private var recentFlights: [PublicFlight] {
        guard searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        return recentCodes.compactMap { code in
            filteredFlights.first {
                $0.displayNumber.caseInsensitiveCompare(code) == .orderedSame
            }
        }
    }

    private var visibleFlights: [PublicFlight] {
        let recentIDs = Set(recentFlights.map(\.id))
        return filteredFlights.filter { !recentIDs.contains($0.id) }
    }

    private var sameCarrierFlights: [PublicFlight] {
        guard searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              leg == .return,
              let preferredCarrier,
              !preferredCarrier.isEmpty else {
            return []
        }
        let recentIDs = Set(recentFlights.map(\.id))
        return flights.filter {
            $0.flight.carrier.name == preferredCarrier && !recentIDs.contains($0.id)
        }
    }

    private var otherCarrierFlights: [PublicFlight] {
        guard let preferredCarrier, !sameCarrierFlights.isEmpty else {
            return visibleFlights
        }
        let recentIDs = Set(recentFlights.map(\.id))
        return flights.filter {
            $0.flight.carrier.name != preferredCarrier && !recentIDs.contains($0.id)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                WizardHeader(
                    title: leg.title,
                    subtitle: flightSubtitle
                )

                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(leg.loadingTitle)
                            .font(.countdown(.subheadline))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 50)
                } else if let errorMessage {
                    VStack(spacing: 14) {
                        ContentUnavailableView {
                            Label("Flight lookup unavailable", systemImage: "airplane.circle")
                        } description: {
                            Text(errorMessage)
                        }

                        Button {
                            Task { await loadFlights() }
                        } label: {
                            Text("Try again")
                                .font(.countdown(.body, weight: .semibold))
                                .fullWidthTapTarget()
                        }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                    }
                } else if flights.isEmpty {
                    ContentUnavailableView(
                        "No flights found",
                        systemImage: "airplane.slash",
                        description: Text("You can still create the countdown manually.")
                    )
                } else {
                    if flights.count > 10 || !searchText.isEmpty {
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField("Airline, time, destination…", text: $searchText)
                        }
                        .padding(.horizontal, 17)
                        .frame(height: 50)
                        .glassEffect(.regular, in: .capsule)
                    }

                    LazyVStack(spacing: 10) {
                        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            ForEach(filteredFlights.prefix(30)) { flight in
                                flightButton(flight)
                            }
                        } else {
                            recentsSection

                            if !sameCarrierFlights.isEmpty {
                                sectionHeader("YOUR AIRLINE")
                                ForEach(sameCarrierFlights) { flight in
                                    flightButton(flight)
                                }

                                if !otherCarrierFlights.isEmpty {
                                    sectionHeader("OTHER FLIGHTS")
                                        .padding(.top, 8)
                                }
                                ForEach(otherCarrierFlights.prefix(30)) { flight in
                                    flightButton(flight)
                                }
                            } else {
                                if !recentFlights.isEmpty, !visibleFlights.isEmpty {
                                    sectionHeader("ALL OTHER FLIGHTS")
                                        .padding(.top, 8)
                                }
                                ForEach(visibleFlights.prefix(30)) { flight in
                                    flightButton(flight)
                                }
                            }
                        }
                    }
                }

            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .wizardFooter {
            Button(action: onSkip) {
                Text(leg.skipTitle)
                    .font(.countdown(.body, weight: .semibold))
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glass)
            .controlSize(.large)
        }
        .task(id: prefetchedFlights?.count) {
            if let prefetchedFlights {
                flights = prefetchedFlights
                isLoading = false
                errorMessage = nil
            } else if isLoading {
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled else { return }
                if let prefetchedFlights {
                    flights = prefetchedFlights
                    isLoading = false
                } else {
                    await loadFlights()
                }
            }
        }
        .task(id: selectedFlight?.id) {
            guard let selectedFlight, isPicked else { return }
            try? await Task.sleep(for: .milliseconds(550))
            guard !Task.isCancelled else { return }
            onSelect(selectedFlight)
        }
    }

    private var flightSubtitle: String {
        switch leg {
        case .outbound:
            var subtitle = "Departing \(originCode) · \(ordinalDate(date))"
            if let tripReturnDate {
                subtitle += " · Back \(ordinalDate(tripReturnDate))"
            }
            return subtitle
        case .return:
            let returning = "Returning \(ordinalDate(date))"
            guard let outboundFlightSummary, !outboundFlightSummary.isEmpty else {
                return returning
            }
            return "\(outboundFlightSummary) out · \(returning)"
        }
    }

    private func ordinalDate(_ date: Date) -> String {
        let day = Calendar.current.component(.day, from: date)
        let suffix: String
        switch day % 10 {
        case 1 where day % 100 != 11: suffix = "st"
        case 2 where day % 100 != 12: suffix = "nd"
        case 3 where day % 100 != 13: suffix = "rd"
        default: suffix = "th"
        }
        return "\(day)\(suffix) \(date.formatted(.dateTime.month(.abbreviated).year(.twoDigits)))"
    }

    private func pick(_ flight: PublicFlight) {
        guard !isPicked else { return }
        selectedFlight = flight
        isPicked = true
    }

    private func flightButton(_ flight: PublicFlight) -> some View {
        Button { pick(flight) } label: {
            FlightResultCard(
                flight: flight,
                leg: leg,
                isSelected: selectedFlight?.id == flight.id
            )
        }
        .buttonStyle(.plain)
        .disabled(isPicked)
        .accessibilityIdentifier("flight-result-\(flight.displayNumber)")
    }

    @ViewBuilder
    private var recentsSection: some View {
        if !recentFlights.isEmpty {
            HStack {
                Text("RECENTLY SELECTED")
                    .font(.countdown(.caption, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Clear all", action: onClearRecents)
                    .font(.countdown(.caption, weight: .semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }

            ForEach(recentFlights) { flight in
                flightButton(flight)
                    .contextMenu {
                        Button(role: .destructive) {
                            onRemoveRecent(flight.displayNumber)
                        } label: {
                            Label("Remove from recents", systemImage: "trash")
                        }
                    }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.countdown(.caption, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private func loadFlights() async {
        isLoading = true
        errorMessage = nil
        do {
            flights = try await PublicTravelAPI.shared.searchFlights(
                origin: originCode,
                destination: destinationCode,
                departureDate: date
            )
            prefetchedFlights = flights
        } catch {
            errorMessage = "Check your connection, or skip this step."
        }
        isLoading = false
    }
}

private struct FlightResultCard: View {
    let flight: PublicFlight
    let leg: TripFlightLeg
    let isSelected: Bool

    private static let codeCycleSeconds: TimeInterval = 2.5

    private var allCodes: [String] {
        let codes = [flight.displayNumber] + (flight.flight.codeshares ?? []).map(\.code)
        var seen = Set<String>()
        return codes.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private var displayTime: String {
        String((leg == .return ? flight.arrival.time : flight.departure.time).prefix(5))
    }

    private var routeLine: String {
        let schedule = leg == .return ? flight.departure : flight.arrival
        let name = schedule.airportName.flatMap { $0.isEmpty ? nil : $0 }
            ?? (schedule.city.isEmpty ? nil : schedule.city)
        guard let name else { return schedule.airportIATA }
        return "\(name) (\(schedule.airportIATA))"
    }

    private var metaLine: String {
        var parts: [String] = []
        let schedule = leg == .return ? flight.arrival : flight.departure
        if let terminal = schedule.terminal,
           let label = terminalLabel(terminal, airport: schedule.airportIATA) {
            parts.append(label)
        }
        if !flight.flight.carrier.name.isEmpty {
            parts.append(flight.flight.carrier.name)
        }
        if let differentDayNote {
            parts.append(differentDayNote)
        }
        return parts.joined(separator: " · ")
    }

    private var differentDayNote: String? {
        let departureDate = String(flight.departure.date.prefix(10))
        let arrivalDate = String(flight.arrival.date.prefix(10))
        guard !arrivalDate.isEmpty, arrivalDate != departureDate else { return nil }
        if leg == .return {
            return formattedDayNote(prefix: "departs", isoDate: departureDate)
        }
        return formattedDayNote(prefix: "arrives", isoDate: arrivalDate)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 10) {
                    Text(displayTime)
                        .font(.countdown(size: 26, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .fixedSize()

                    codesText

                    Spacer(minLength: 0)
                }

                Text(routeLine)
                    .font(.countdown(.subheadline, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(metaLine)
                    .font(.countdown(.caption))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if let tailfin = flight.flight.carrier.tailfinImage,
               let url = URL(string: tailfin) {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .scaledToFit()
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 64, height: 44)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(
            isSelected ? Color.green.opacity(0.08) : Color.clear,
            in: .rect(cornerRadius: 16)
        )
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(
                    isSelected ? Color.green.opacity(0.6) : Color.clear,
                    lineWidth: 1.5
                )
        }
        .overlay(alignment: .topTrailing) {
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.system(size: 18))
                    .padding(8)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var codesText: some View {
        let codes = allCodes
        if codes.count <= 1 {
            codeText(codes.first ?? flight.displayNumber)
        } else {
            HStack(spacing: 4) {
                codeText(codes[0])
                codeText("/")
                let shares = Array(codes.dropFirst())
                TimelineView(.periodic(from: .distantPast, by: Self.codeCycleSeconds)) { context in
                    let tick = context.date.timeIntervalSinceReferenceDate
                        / Self.codeCycleSeconds
                    let index = Int(tick) % shares.count
                    codeText(shares[index])
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.4), value: index)
                }
            }
        }
    }

    private func codeText(_ code: String) -> some View {
        Text(code)
            .font(.system(.caption, design: .monospaced).weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private func formattedDayNote(prefix: String, isoDate: String) -> String? {
        let input = DateFormatter()
        input.locale = Locale(identifier: "en_US_POSIX")
        input.dateFormat = "yyyy-MM-dd"
        guard let date = input.date(from: isoDate) else { return nil }

        let output = DateFormatter()
        output.locale = Locale(identifier: "en_GB")
        output.dateFormat = "d MMM"
        return "\(prefix) \(output.string(from: date))"
    }

    private func terminalLabel(_ raw: String, airport: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return nil }
        let compact = value
            .replacingOccurrences(
                of: "terminal",
                with: "",
                options: [.caseInsensitive, .anchored]
            )
            .trimmingCharacters(in: .whitespaces)
            .uppercased()
        if airport.uppercased() == "LGW" {
            if compact == "N" || compact == "NORTH" { return "North Terminal" }
            if compact == "S" || compact == "SOUTH" { return "South Terminal" }
        }
        if value.lowercased().hasPrefix("terminal") { return value }
        return "Terminal \(value)"
    }
}

private struct DestinationLookupStep: View {
    let airport: String
    let arrivalCity: String
    @Binding var destination: String
    let onContinue: () -> Void

    @State private var results: [PublicDestination] = []
    @State private var isLoading = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                WizardHeader(
                    title: "Where are you staying?",
                    subtitle: destinationSubtitle
                )

                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Hotel, resort, city, or place", text: $destination)
                        .textInputAutocapitalization(.words)
                    if isLoading { ProgressView().controlSize(.small) }
                }
                .padding(.horizontal, 17)
                .frame(height: 50)
                .glassEffect(.regular, in: .capsule)

                LazyVStack(spacing: 10) {
                    if destination.isEmpty, !arrivalCity.isEmpty {
                        Button { destination = arrivalCity } label: {
                            destinationRow(
                                title: arrivalCity,
                                subtitle: "Use the arrival city",
                                systemImage: "airplane.arrival"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(Array(results.enumerated()), id: \.offset) { _, result in
                        Button { destination = result.displayName } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "mappin.and.ellipse")
                                    .foregroundStyle(.orange)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.displayName)
                                        .font(.countdown(.body, weight: .semibold))
                                    if let minutes = result.driveMinutes {
                                        Text("About \(minutes) min from the airport")
                                            .font(.countdown(.caption))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.tertiary)
                            }
                            .foregroundStyle(.primary)
                            .padding(17)
                            .fullWidthTapTarget(minHeight: 64, alignment: .leading)
                            .glassEffect(.clear.interactive(), in: .rect(cornerRadius: 19))
                        }
                        .buttonStyle(.plain)
                    }
                }

            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .task(id: destination) { await loadDestinations() }
        .wizardFooter {
            Button(action: onContinue) {
                Text(destination.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Skip for now" : "Continue")
                    .font(.countdown(.body, weight: .semibold))
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
    }

    private func loadDestinations() async {
        let query = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !airport.isEmpty, query.count >= 3 else {
            results = []
            isLoading = false
            return
        }
        isLoading = true
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        results = await PublicTravelAPI.shared.searchDestinations(airport: airport, query: query)
        isLoading = false
    }

    private var destinationSubtitle: String {
        if airport.isEmpty {
            return "Add a destination now, or leave it blank and add one later."
        }
        return "Use your arrival city or search for where you’re staying. You can add this later."
    }

    private func destinationRow(title: String, subtitle: String, systemImage: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .foregroundStyle(.cyan)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.countdown(.body, weight: .semibold))
                Text(subtitle)
                    .font(.countdown(.caption))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .foregroundStyle(.primary)
        .padding(17)
        .fullWidthTapTarget(minHeight: 64, alignment: .leading)
        .glassEffect(.clear.interactive(), in: .rect(cornerRadius: 19))
    }
}

private struct CountdownStyleStep: View {
    @Binding var theme: EventTheme
    @Binding var selectedPhoto: PhotosPickerItem?
    let photoData: Data?
    @Binding var isFeatured: Bool
    let onContinue: () -> Void

    var body: some View {
        let selectedTheme = theme

        ScrollView {
            VStack(spacing: 24) {
                WizardHeader(
                    title: "Choose the look",
                    subtitle: "Choose a colour or add a photo"
                )

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3),
                    spacing: 14
                ) {
                    ForEach(EventTheme.allCases, id: \.self) { option in
                        Button { theme = option } label: {
                            VStack(spacing: 8) {
                                ZStack {
                                    Circle()
                                        .fill(LinearGradient(colors: option.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                    if theme == option {
                                        Image(systemName: "checkmark")
                                            .font(.headline.weight(.bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                                .frame(width: 58, height: 58)

                                Text(option.title)
                                    .font(.countdown(.caption, weight: .semibold))
                                    .foregroundStyle(.primary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 82)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.title)
                        .accessibilityValue(theme == option ? "Selected" : "")
                    }
                }

                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    ZStack {
                        if let photoData, let image = UIImage(data: photoData) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                        } else {
                            LinearGradient(colors: selectedTheme.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                        }

                        Label(photoData == nil ? "Add a photo" : "Change photo", systemImage: "photo")
                            .font(.countdown(.body, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .glassEffect(.regular.interactive(), in: .capsule)
                    }
                    .frame(height: 180)
                    .clipShape(.rect(cornerRadius: 26))
                }
                .buttonStyle(.plain)

                Toggle("Make this my main countdown", isOn: $isFeatured)
                    .font(.countdown(.body, weight: .medium))
                    .padding(17)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))

            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .wizardFooter {
            Button(action: onContinue) {
                Text("Continue")
                    .font(.countdown(.body, weight: .semibold))
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .tint(theme.primaryColor)
            .controlSize(.large)
        }
    }
}

private struct CountdownNotificationStep: View {
    @Binding var settings: EventNotificationSettings
    let onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                WizardHeader(
                    title: "How often would you like reminders?",
                    subtitle: "Choose a schedule, or leave them off"
                )

                VStack(spacing: 0) {
                    ForEach(NotificationCadence.allCases, id: \.self) { cadence in
                        Button {
                            settings.cadence = cadence
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: notificationIcon(for: cadence))
                                    .foregroundStyle(cadence == settings.cadence ? .cyan : .secondary)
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

                        if cadence != NotificationCadence.allCases.last {
                            Divider().opacity(0.45).padding(.leading, 56)
                        }
                    }
                }
                .glassEffect(.regular, in: .rect(cornerRadius: 22))

                if settings.cadence == .custom {
                    Stepper(value: $settings.customIntervalDays, in: 1...30) {
                        LabeledContent("Frequency") {
                            Text(settings.customIntervalDays == 1 ? "Every day" : "Every \(settings.customIntervalDays) days")
                                .fontWeight(.semibold)
                        }
                    }
                    .padding(18)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
                }

                if settings.isEnabled {
                    DatePicker("Reminder time", selection: reminderTime, displayedComponents: .hourAndMinute)
                        .font(.countdown(.body, weight: .medium))
                        .padding(18)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20))
                }

                Label(
                    "Countdown automatically balances reminders across all your events and prioritises the ones coming up next.",
                    systemImage: "lock.shield"
                )
                .font(.countdown(.footnote))
                .foregroundStyle(.secondary)

            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .wizardFooter {
            Button(action: onContinue) {
                Text("Continue")
                    .font(.countdown(.body, weight: .semibold))
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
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
            let components = Calendar.current.dateComponents([.hour, .minute], from: date)
            settings.hour = components.hour ?? 9
            settings.minute = components.minute ?? 0
        }
    }

    private func notificationIcon(for cadence: NotificationCadence) -> String {
        switch cadence {
        case .off: "bell.slash"
        case .milestones: "flag.checkered"
        case .weekly: "calendar"
        case .daily: "sun.max"
        case .custom: "slider.horizontal.3"
        }
    }
}

private struct HolidayTripSummaryStep: View {
    let event: CountdownEvent
    let departureAirport: TravelAirport?
    let onEdit: (WizardStep) -> Void
    let onContinue: () -> Void

    private var travel: TravelDetails? { event.travelDetails }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                WizardHeader(
                    title: "Your \(event.title) trip",
                    subtitle: "Tap any row to edit"
                )

                Spacer().frame(height: 24)

                VStack(spacing: 0) {
                    summaryRow(
                        label: "TRIP NAME",
                        value: event.title,
                        systemImage: "pencil.and.scribble",
                        isSet: true,
                        identifier: "trip-summary-name"
                    ) {
                        onEdit(.details)
                    }
                    rowDivider
                    summaryRow(
                        label: "FLYING FROM",
                        value: departureAirport?.displayName ?? "Not flying",
                        systemImage: "airplane.departure",
                        isSet: departureAirport != nil,
                        identifier: "trip-summary-airport"
                    ) {
                        onEdit(.airport)
                    }
                    rowDivider
                    summaryRow(
                        label: "DEPARTURE",
                        value: event.targetDate.formatted(date: .long, time: .omitted),
                        systemImage: "calendar",
                        isSet: true,
                        identifier: "trip-summary-departure"
                    ) {
                        onEdit(.tripDepartureDate(departureAirport))
                    }
                    rowDivider
                    summaryRow(
                        label: "OUTBOUND FLIGHT",
                        value: travel?.flightText ?? optionalValue,
                        systemImage: "airplane",
                        isSet: travel?.flightText != nil,
                        identifier: "trip-summary-outbound"
                    ) {
                        if let departureAirport {
                            onEdit(.flight(
                                departureAirport,
                                departureDate: event.targetDate,
                                returnDate: event.endDate
                            ))
                        } else {
                            onEdit(.airport)
                        }
                    }
                    rowDivider
                    summaryRow(
                        label: "RETURNING",
                        value: event.endDate?.formatted(date: .long, time: .omitted) ?? optionalValue,
                        systemImage: "calendar.badge.clock",
                        isSet: event.endDate != nil,
                        identifier: "trip-summary-return-date"
                    ) {
                        onEdit(.tripReturnDate(event.targetDate))
                    }
                    rowDivider
                    summaryRow(
                        label: "RETURN FLIGHT",
                        value: travel?.returnFlightText ?? optionalValue,
                        systemImage: "airplane.arrival",
                        isSet: travel?.returnFlightText != nil,
                        identifier: "trip-summary-return-flight"
                    ) {
                        if let departureAirport,
                           let returnDate = event.endDate,
                           let originCode = travel?.arrivalAirport,
                           !originCode.isEmpty {
                            onEdit(.returnFlight(
                                departureAirport,
                                originCode: originCode,
                                returnDate: returnDate,
                                outboundFlightSummary: travel?.flightText
                            ))
                        } else if let departureAirport {
                            onEdit(.flight(
                                departureAirport,
                                departureDate: event.targetDate,
                                returnDate: event.endDate
                            ))
                        } else {
                            onEdit(.airport)
                        }
                    }
                    rowDivider
                    summaryRow(
                        label: "STAYING IN",
                        value: travel?.destinationText ?? optionalValue,
                        systemImage: "mappin.and.ellipse",
                        isSet: travel?.destinationText != nil,
                        identifier: "trip-summary-staying"
                    ) {
                        onEdit(.destination)
                    }
                    rowDivider
                    summaryRow(
                        label: "REMINDERS",
                        value: reminderValue,
                        systemImage: "bell",
                        isSet: event.notificationSettings?.isEnabled == true,
                        identifier: "trip-summary-reminders"
                    ) {
                        onEdit(.notifications(.holiday))
                    }
                }
                .glassEffect(.regular, in: .rect(cornerRadius: 20))

                if !event.note.isEmpty {
                    Text(event.note)
                        .font(.countdown(.subheadline))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 18)
                }

                Spacer().frame(height: 32)
            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .wizardFooter {
            Button(action: onContinue) {
                HStack(spacing: 10) {
                    Image(systemName: "airplane.departure")
                    Text("Continue")
                }
                .font(.countdown(.body, weight: .semibold))
                .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .tint(event.theme.primaryColor)
            .controlSize(.large)
            .accessibilityIdentifier("trip-summary-continue")
        }
    }

    private var optionalValue: String { "Add now, or later" }

    private var reminderValue: String {
        guard let settings = event.notificationSettings, settings.isEnabled else {
            return optionalValue
        }
        return settings.cadence.title
    }

    private func summaryRow(
        label: String,
        value: String,
        systemImage: String,
        isSet: Bool,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isSet ? Color.green : Color.secondary)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 2) {
                    rowLabel(label)
                    if isSet {
                        Text(value)
                            .font(.countdown(.body, weight: .semibold))
                            .foregroundStyle(.primary)
                    } else {
                        HStack(spacing: 5) {
                            Image(systemName: "plus.circle")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.blue)
                            Text(value)
                                .font(.countdown(.body, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer(minLength: 12)
                chevron
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .fullWidthTapTarget(minHeight: 66, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func rowLabel(_ text: String) -> some View {
        Text(text)
            .font(.countdown(size: 13, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(.tertiary)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.tertiary)
    }

    private var rowDivider: some View {
        Divider()
            .opacity(0.12)
            .padding(.horizontal, 20)
    }
}

private struct CountdownSummaryStep: View {
    let event: CountdownEvent
    let imageData: Data?
    let buttonTitle: String
    let onSave: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                WizardHeader(
                    eyebrow: "Ready",
                    title: "Start the countdown",
                    subtitle: "You can edit every detail later."
                )

                GeometryReader { proxy in
                    ZStack(alignment: .bottomLeading) {
                        EventBackdrop(event: event, imageData: imageData)
                            .frame(width: proxy.size.width, height: proxy.size.height)

                        VStack(alignment: .leading, spacing: 6) {
                            Text(event.statusText().uppercased())
                                .font(.countdown(.caption, weight: .bold))
                                .tracking(1.3)
                                .foregroundStyle(.white.opacity(0.72))
                            Text(event.title)
                                .font(.countdown(.title, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(3)
                                .minimumScaleFactor(0.72)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(22)
                    }
                }
                .frame(height: 260)
                .clipShape(.rect(cornerRadius: 28))

                VStack(spacing: 8) {
                    CountdownDetailRow(
                        label: "Date",
                        value: event.nextTargetDate().formatted(
                            date: .long,
                            time: event.includesTime ? .shortened : .omitted
                        )
                    )
                    if event.repeatsYearly {
                        Divider()
                        CountdownDetailRow(label: "Repeats", value: "Every year")
                    }
                    if let endDate = event.nextEndDate() {
                        Divider()
                        CountdownDetailRow(
                            label: "Return",
                            value: endDate.formatted(date: .long, time: .omitted)
                        )
                    }
                    if let travel = event.travelDetails {
                        if let route = travel.routeText {
                            Divider()
                            CountdownDetailRow(label: "Route", value: route)
                        }
                        if let flight = travel.flightText {
                            Divider()
                            CountdownDetailRow(label: "Flight", value: flight)
                        }
                        if let destination = travel.destinationText {
                            Divider()
                            CountdownDetailRow(label: "Staying", value: destination)
                        }
                    }
                    if let notifications = event.notificationSettings, notifications.isEnabled {
                        Divider()
                        CountdownDetailRow(label: "Reminders", value: notifications.cadence.title)
                    }
                }
                .font(.countdown(.body))
                .padding(16)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))

            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .wizardFooter {
            Button(action: onSave) {
                Label(
                    buttonTitle,
                    systemImage: buttonTitle == "Continue" ? "arrow.right" : "sparkles"
                )
                    .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .tint(event.theme.primaryColor)
            .controlSize(.large)
        }
    }
}

private enum HolidayExtrasAccountOutcome: Equatable {
    case completed
    case verificationRequired(phoneEnding: String?)
    case passwordRequired
}

private enum HolidayExtrasAccountMode: Equatable {
    case email
    case verification(phoneEnding: String?)
    case password
}

private struct HolidayExtrasAccountStep: View {
    @Binding var email: String
    let onBegin: @MainActor (String) async throws -> HolidayExtrasAccountOutcome
    let onRequestCode: @MainActor (String) async throws -> HolidayExtrasAccountOutcome
    let onVerifyCode: @MainActor (String, String) async throws -> Void
    let onPassword: @MainActor (String, String) async throws -> Void

    private enum FocusedField: Hashable {
        case email
        case code
        case password
    }

    @FocusState private var focusedField: FocusedField?
    @State private var mode = HolidayExtrasAccountMode.email
    @State private var code = ""
    @State private var password = ""
    @State private var isWorking = false
    @State private var errorMessage: String?

    private var normalizedEmail: String {
        HolidayExtrasAccountService.normalized(email)
    }

    private var isValidEmail: Bool {
        HolidayExtrasAccountService.isValid(normalizedEmail)
    }

    private var title: String {
        switch mode {
        case .email: "Save with Holiday Extras"
        case .verification: "Check your email"
        case .password: "Sign in to Holiday Extras"
        }
    }

    private var subtitle: String {
        switch mode {
        case .email:
            "We’ll create or connect your free account and add this trip."
        case .verification(let phoneEnding):
            if let phoneEnding, !phoneEnding.isEmpty {
                "Enter the 6-digit code sent by email and to your phone ending \(phoneEnding)."
            } else {
                "Enter the 6-digit code sent to your email and phone."
            }
        case .password:
            "Use the password for \(normalizedEmail)."
        }
    }

    private var canSubmit: Bool {
        switch mode {
        case .email: isValidEmail
        case .verification: code.count == 6
        case .password: !password.isEmpty
        }
    }

    private var buttonTitle: String {
        switch mode {
        case .email: "Create holiday countdown"
        case .verification: "Verify & create countdown"
        case .password: "Sign in & create countdown"
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                WizardHeader(
                    eyebrow: mode == .email ? "One last step" : "Account found",
                    title: title,
                    subtitle: subtitle
                )

                credentialsCard

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.countdown(.subheadline, weight: .medium))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("holiday-extras-account-error")
                }
            }
            .wizardScreenContent()
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            if email.isEmpty {
                focusedField = .email
            }
        }
        .wizardFooter {
            Button(action: submit) {
                Group {
                    if isWorking {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Saving trip…")
                        }
                    } else {
                        Label(buttonTitle, systemImage: "sparkles")
                    }
                }
                .font(.countdown(.body, weight: .semibold))
                .fullWidthTapTarget()
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(!canSubmit || isWorking)
            .accessibilityIdentifier("create-holiday-countdown")
        }
    }

    @ViewBuilder
    private var credentialsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch mode {
            case .email:
                fieldLabel("EMAIL ADDRESS")
                TextField("you@example.com", text: $email)
                    .font(.countdown(.body, weight: .medium))
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($focusedField, equals: .email)
                    .onSubmit(submit)
                    .accessibilityIdentifier("holiday-extras-email")

                Divider()

                Label("Account only · no marketing emails", systemImage: "lock.shield")
                    .font(.countdown(.footnote, weight: .semibold))
                    .foregroundStyle(.secondary)

            case .verification:
                accountEmail
                Divider()
                fieldLabel("6-DIGIT CODE")
                TextField("123456", text: $code)
                    .font(.countdown(.title2, weight: .bold))
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .focused($focusedField, equals: .code)
                    .onChange(of: code) { _, value in
                        code = String(value.filter(\.isNumber).prefix(6))
                        errorMessage = nil
                    }
                    .accessibilityIdentifier("holiday-extras-code")
                Divider()
                accountActions

                Button {
                    Task { await resendCode() }
                } label: {
                    Text("Send a new code")
                        .fullWidthTapTarget(minHeight: 44)
                }
                .buttonStyle(.plain)
                .font(.countdown(.footnote, weight: .semibold))
                .foregroundStyle(.secondary)
                .disabled(isWorking)
                .accessibilityIdentifier("holiday-extras-resend-code")

            case .password:
                accountEmail
                Divider()
                fieldLabel("PASSWORD")
                SecureField("Password", text: $password)
                    .font(.countdown(.body, weight: .medium))
                    .textContentType(.password)
                    .submitLabel(.done)
                    .focused($focusedField, equals: .password)
                    .onSubmit(submit)
                    .accessibilityIdentifier("holiday-extras-password")
                Divider()
                accountActions
            }
        }
        .padding(18)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private var accountEmail: some View {
        Label(normalizedEmail, systemImage: "person.crop.circle")
            .font(.countdown(.subheadline, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private var accountActions: some View {
        HStack(spacing: 8) {
            Button("Change email") {
                mode = .email
                code = ""
                password = ""
                errorMessage = nil
                focusedField = .email
            }
            .fullWidthTapTarget(minHeight: 44)

            Divider().frame(height: 20)

            Button(mode == .password ? "Send a code" : "Use password") {
                errorMessage = nil
                if mode == .password {
                    Task { await resendCode() }
                } else {
                    mode = .password
                    focusedField = .password
                }
            }
            .fullWidthTapTarget(minHeight: 44)
        }
        .buttonStyle(.plain)
        .font(.countdown(.footnote, weight: .semibold))
        .foregroundStyle(.secondary)
    }

    private func fieldLabel(_ value: String) -> some View {
        Text(value)
            .font(.countdown(.caption, weight: .bold))
            .tracking(1.1)
            .foregroundStyle(.secondary)
    }

    private func submit() {
        guard canSubmit, !isWorking else { return }
        focusedField = nil
        errorMessage = nil
        isWorking = true

        Task { @MainActor in
            do {
                switch mode {
                case .email:
                    apply(try await onBegin(normalizedEmail))
                case .verification:
                    try await onVerifyCode(normalizedEmail, code)
                case .password:
                    try await onPassword(normalizedEmail, password)
                }
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription
                    ?? "We couldn’t create your countdown. Please try again."
            }
            isWorking = false
        }
    }

    @MainActor
    private func resendCode() async {
        guard !isWorking else { return }
        isWorking = true
        code = ""
        errorMessage = nil
        do {
            apply(try await onRequestCode(normalizedEmail))
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? "We couldn’t send a code. Please try again."
        }
        isWorking = false
    }

    private func apply(_ outcome: HolidayExtrasAccountOutcome) {
        switch outcome {
        case .completed:
            break
        case .verificationRequired(let phoneEnding):
            mode = .verification(phoneEnding: phoneEnding)
            focusedField = .code
        case .passwordRequired:
            mode = .password
            focusedField = .password
            errorMessage = HolidayExtrasAccountError.verificationUnavailable.errorDescription
        }
    }
}

private struct TravelAirport: Identifiable, Hashable {
    let code: String
    let name: String
    let city: String
    var id: String { code }
    var displayName: String { city == name ? city : "\(city) \(name)" }

    static let all: [TravelAirport] = [
        .init(code: "LHR", name: "Heathrow", city: "London"),
        .init(code: "LGW", name: "Gatwick", city: "London"),
        .init(code: "STN", name: "Stansted", city: "London"),
        .init(code: "LTN", name: "Luton", city: "London"),
        .init(code: "LCY", name: "London City", city: "London"),
        .init(code: "MAN", name: "Manchester", city: "Manchester"),
        .init(code: "BHX", name: "Birmingham", city: "Birmingham"),
        .init(code: "BRS", name: "Bristol", city: "Bristol"),
        .init(code: "EMA", name: "East Midlands", city: "Nottingham"),
        .init(code: "LPL", name: "Liverpool John Lennon", city: "Liverpool"),
        .init(code: "NCL", name: "Newcastle", city: "Newcastle"),
        .init(code: "LBA", name: "Leeds Bradford", city: "Leeds"),
        .init(code: "EDI", name: "Edinburgh", city: "Edinburgh"),
        .init(code: "GLA", name: "Glasgow", city: "Glasgow"),
        .init(code: "BFS", name: "Belfast International", city: "Belfast"),
        .init(code: "CWL", name: "Cardiff", city: "Cardiff"),
        .init(code: "BOH", name: "Bournemouth", city: "Bournemouth"),
        .init(code: "SOU", name: "Southampton", city: "Southampton")
    ]
}
