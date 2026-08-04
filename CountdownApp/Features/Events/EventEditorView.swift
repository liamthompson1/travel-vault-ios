import PhotosUI
import SwiftUI
import UIKit

struct EventEditorView: View {
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let eventID: UUID
    private let createdAt: Date
    private let originalImageFilename: String?
    private let existingImageData: Data?

    @State private var title: String
    @State private var targetDate: Date
    @State private var endDate: Date?
    @State private var includesTime: Bool
    @State private var repeatsYearly: Bool
    @State private var category: EventCategory
    @State private var theme: EventTheme
    @State private var note: String
    @State private var isFeatured: Bool
    @State private var travelDetails: TravelDetails?
    @State private var notificationSettings: EventNotificationSettings
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var newPhotoData: Data?
    @State private var countdownImageCrop: EventImageCrop
    @State private var widgetImageCrop: EventImageCrop
    @State private var photoCropRequest: PhotoCropRequest?
    @State private var removesPhoto = false
    @State private var errorMessage: String?
    @State private var showsDeleteConfirmation = false
    @State private var showsMagicEdit = false
    @State private var showsDepartureAirportPicker = false
    @State private var showsDestinationPicker = false
    @State private var flightPickerRequest: EditorFlightPickerRequest?

    init(event: CountdownEvent, existingImageData: Data?) {
        eventID = event.id
        createdAt = event.createdAt
        originalImageFilename = event.imageFilename
        self.existingImageData = existingImageData
        _title = State(initialValue: event.title)
        _targetDate = State(initialValue: event.nextTargetDate())
        _endDate = State(initialValue: event.nextEndDate())
        _includesTime = State(initialValue: event.category == .birthday ? false : event.includesTime)
        _repeatsYearly = State(
            initialValue: event.category == .holiday ? false : event.repeatsYearly
        )
        _category = State(initialValue: event.category)
        _theme = State(initialValue: event.theme)
        _note = State(initialValue: event.note)
        _isFeatured = State(initialValue: event.isFeatured)
        _travelDetails = State(initialValue: event.travelDetails)
        _notificationSettings = State(initialValue: event.notificationSettings ?? .off)
        _countdownImageCrop = State(initialValue: event.countdownImageCrop ?? .centered)
        _widgetImageCrop = State(initialValue: event.widgetImageCrop ?? .centered)
    }

    var body: some View {
        let hasCurrentPhoto = currentPhotoData != nil

        NavigationStack {
            Form {
                if PinyataMagicService.shared.availability == .available {
                    Section {
                        Button {
                            CountdownAnalytics.trackClick(
                                "pinyata_magic_edit_opened",
                                value: category.rawValue
                            )
                            showsMagicEdit = true
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "apple.intelligence")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .frame(width: 42, height: 42)
                                    .background(.primary.opacity(0.08), in: .circle)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Edit with Pinyata")
                                        .font(.countdown(.body, weight: .bold))
                                    Text("Say what you want to change")
                                        .font(.countdown(.caption))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.tertiary)
                            }
                            .foregroundStyle(.primary)
                            .fullWidthTapTarget(minHeight: 58)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("pinyata-magic-edit")
                    }
                }

                Section {
                    TextField("Name", text: $title)
                        .accessibilityIdentifier("editor-name-field")
                    Picker("Type", selection: $category) {
                        ForEach(EventCategory.allCases, id: \.self) { category in
                            Label(category.title, systemImage: category.systemImage).tag(category)
                        }
                    }
                    DatePicker(
                        category == .holiday ? "Departure" : "Date",
                        selection: category == .holiday
                            ? tripDepartureDate
                            : $targetDate,
                        in: Date.distantPast...,
                        displayedComponents: .date
                    )
                    .accessibilityIdentifier(
                        category == .holiday
                            ? "editor-trip-departure-date"
                            : "editor-date"
                    )
                    if category == .birthday {
                        LabeledContent("Time", value: "Midday")
                            .accessibilityIdentifier("birthday-time-default")
                    } else {
                        Toggle(
                            category == .holiday
                                ? "Add a departure time"
                                : "Use a specific time",
                            isOn: $includesTime
                        )
                        if includesTime {
                            DatePicker("Time", selection: $targetDate, displayedComponents: .hourAndMinute)
                        }
                    }
                    if category == .holiday {
                        Toggle("Add a return date", isOn: hasEndDate)
                        if endDate != nil {
                            DatePicker(
                                "Return",
                                selection: tripReturnDate,
                                in: targetDate...,
                                displayedComponents: .date
                            )
                            .accessibilityIdentifier("editor-trip-return-date")
                        }
                    }
                    if category == .birthday {
                        LabeledContent("Repeats", value: "Every year")
                            .accessibilityIdentifier("birthday-recurrence-default")
                    } else if category != .holiday {
                        Toggle("Repeat every year", isOn: $repeatsYearly)
                    }
                    Toggle("Main countdown", isOn: $isFeatured)
                } header: {
                    Text("Countdown")
                } footer: {
                    if category != .birthday, !includesTime {
                        Text("No time selected: this countdown reaches zero at midday.")
                    }
                }

                if category == .holiday {
                    Section {
                        tripDetailsEditor
                    } header: {
                        Text("Trip")
                    } footer: {
                        if travelDetails != nil {
                            Text("Check flight details against your booking before travelling.")
                        }
                    }
                }

                Section("Look") {
                    Picker("Colour", selection: $theme) {
                        ForEach(EventTheme.allCases, id: \.self) { theme in
                            Label(theme.title, systemImage: "circle.fill")
                                .foregroundStyle(theme.primaryColor)
                                .tag(theme)
                        }
                    }

                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label(hasCurrentPhoto ? "Change photo" : "Choose a photo", systemImage: "photo")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("editor-photo-picker")
                    .simultaneousGesture(TapGesture().onEnded {
                        CountdownAnalytics.trackClick(
                            "editor_photo_picker_opened",
                            value: hasCurrentPhoto ? "replace" : "add"
                        )
                    })

                    if currentPhotoData != nil {
                        Button {
                            CountdownAnalytics.trackClick(
                                "editor_photo_reposition_opened"
                            )
                            guard let currentPhotoData else { return }
                            photoCropRequest = PhotoCropRequest(
                                imageData: currentPhotoData,
                                title: title,
                                initialCountdownCrop: countdownImageCrop,
                                initialWidgetCrop: widgetImageCrop,
                                replacesImage: false
                            )
                        } label: {
                            Label("Reposition photo", systemImage: "crop")
                                .fullWidthTapTarget(minHeight: 44, alignment: .leading)
                        }
                        .accessibilityIdentifier("editor-reposition-photo")

                        Button(role: .destructive) {
                            CountdownAnalytics.trackClick(
                                "editor_photo_removed"
                            )
                            newPhotoData = nil
                            removesPhoto = true
                            countdownImageCrop = .centered
                            widgetImageCrop = .centered
                        } label: {
                            Text("Remove photo")
                                .fullWidthTapTarget(minHeight: 44, alignment: .leading)
                        }
                    }
                }

                Section("Notes") {
                    TextField("Add an optional note", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    if PinyataMagicService.shared.availability == .available {
                        PinyataReminderSuggestionCard(
                            event: currentDraftEvent,
                            settings: $notificationSettings
                        )
                    }

                    Picker("Schedule", selection: $notificationSettings.cadence) {
                        ForEach(NotificationCadence.allCases, id: \.self) { cadence in
                            VStack(alignment: .leading) {
                                Text(cadence.title)
                                Text(cadence.detail)
                            }
                            .tag(cadence)
                        }
                    }

                    if notificationSettings.cadence == .custom {
                        Stepper(
                            notificationSettings.customIntervalDays == 1
                                ? "Every day"
                                : "Every \(notificationSettings.customIntervalDays) days",
                            value: $notificationSettings.customIntervalDays,
                            in: 1...30
                        )
                    }

                    if notificationSettings.isEnabled {
                        DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text("Reminders are scheduled privately on this iPhone.")
                }

                Section {
                    Button(role: .destructive) {
                        CountdownAnalytics.trackClick(
                            "delete_confirmation_opened",
                            value: category.rawValue
                        )
                        showsDeleteConfirmation = true
                    } label: {
                        Label("Delete countdown", systemImage: "trash")
                            .foregroundStyle(.red)
                            .fullWidthTapTarget(minHeight: 48, alignment: .leading)
                    }
                    .tint(.red)
                    .accessibilityIdentifier("delete-countdown-button")
                }
                .confirmationDialog(
                    "Delete this countdown?",
                    isPresented: $showsDeleteConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Delete countdown", role: .destructive) {
                        CountdownAnalytics.trackClick(
                            "delete_confirmed",
                            value: category.rawValue
                        )
                        deleteEvent()
                    }
                    Button("Cancel", role: .cancel) {
                        CountdownAnalytics.trackClick(
                            "delete_cancelled",
                            value: category.rawValue
                        )
                    }
                } message: {
                    Text("This can’t be undone.")
                }
            }
            .trackCountdownScroll(screen: "event-editor")
            .navigationTitle("Edit countdown")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        CountdownAnalytics.trackClick(
                            "editor_cancelled",
                            value: category.rawValue
                        )
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .frame(width: 44, height: 44)
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel")
                    .accessibilityIdentifier("editor-cancel-button")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        CountdownAnalytics.trackClick(
                            "editor_save_tapped",
                            value: category.rawValue
                        )
                        Task { await save() }
                    }
                    .fontWeight(.semibold)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("editor-save-button")
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .task(id: selectedPhoto) {
                guard let selectedPhoto else { return }
                defer { self.selectedPhoto = nil }

                guard let data = try? await selectedPhoto.loadTransferable(type: Data.self),
                      UIImage(data: data) != nil else {
                    CountdownAnalytics.trackError(
                        code: "photo-load-failed",
                        component: "photo"
                    )
                    errorMessage = "That photo couldn’t be loaded. Please choose another one."
                    return
                }

                CountdownAnalytics.trackAutomatic(
                    "photo_loaded",
                    value: "editor"
                )
                photoCropRequest = PhotoCropRequest(
                    imageData: data,
                    title: title,
                    initialCountdownCrop: .centered,
                    initialWidgetCrop: .centered,
                    replacesImage: true
                )
            }
            .fullScreenCover(item: $photoCropRequest) { request in
                PhotoCropFlow(
                    imageData: request.imageData,
                    title: request.title,
                    initialCountdownCrop: request.initialCountdownCrop,
                    initialWidgetCrop: request.initialWidgetCrop
                ) { countdownCrop, widgetCrop in
                    countdownImageCrop = countdownCrop
                    widgetImageCrop = widgetCrop
                    if request.replacesImage {
                        newPhotoData = request.imageData
                    }
                    removesPhoto = false
                    photoCropRequest = nil
                    CountdownAnalytics.trackAutomatic(
                        "photo_crop_applied",
                        value: "editor"
                    )
                }
            }
            .sheet(isPresented: $showsMagicEdit) {
                PinyataMagicEditSheet(event: currentDraftEvent) { draft in
                    applyMagicDraft(draft)
                }
            }
            .sheet(isPresented: $showsDepartureAirportPicker) {
                EditorAirportPicker(
                    selectedCode: travelDetails?.departureAirport ?? ""
                ) { airport in
                    applyDepartureAirport(airport)
                    showsDepartureAirportPicker = false
                }
            }
            .sheet(item: $flightPickerRequest) { request in
                EditorFlightPicker(request: request) { flight in
                    applyFlight(flight, leg: request.leg)
                    flightPickerRequest = nil
                }
            }
            .sheet(isPresented: $showsDestinationPicker) {
                EditorDestinationPicker(
                    airport: travelDetails?.arrivalAirport ?? "",
                    initialValue: travelDetails?.finalDestination ?? ""
                ) { destination in
                    let value = destination.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )
                    travelDetails?.finalDestination = value.isEmpty ? nil : value
                    showsDestinationPicker = false
                }
            }
            .onChange(of: photoCropRequest) { oldValue, newValue in
                if oldValue != nil, newValue == nil {
                    CountdownAnalytics.trackPage(.editor)
                }
            }
            .onAppear {
                CountdownAnalytics.trackPage(.editor)
            }
            .onChange(of: targetDate) { _, newTargetDate in
                CountdownAnalytics.trackCapture(
                    "editor_field_changed",
                    value: "date"
                )
                guard let endDate, endDate < newTargetDate else { return }
                self.endDate = Calendar.current.date(byAdding: .day, value: 7, to: newTargetDate)
                    ?? newTargetDate
            }
            .onChange(of: category) { _, newCategory in
                CountdownAnalytics.trackCapture(
                    "editor_field_changed",
                    value: "category:\(newCategory.rawValue)"
                )
                if newCategory == .holiday {
                    repeatsYearly = false
                    return
                }
                guard newCategory == .birthday else { return }
                includesTime = false
                repeatsYearly = true
                endDate = nil
                travelDetails = nil
            }
            .onChange(of: includesTime) { _, value in
                CountdownAnalytics.trackCapture(
                    "editor_field_changed",
                    value: "specific-time:\(value)"
                )
            }
            .onChange(of: endDate) { _, value in
                CountdownAnalytics.trackCapture(
                    "editor_field_changed",
                    value: "return-date:\(value != nil)"
                )
            }
            .onChange(of: repeatsYearly) { _, value in
                CountdownAnalytics.trackCapture(
                    "editor_field_changed",
                    value: "repeats-yearly:\(value)"
                )
            }
            .onChange(of: isFeatured) { _, value in
                CountdownAnalytics.trackCapture(
                    "editor_field_changed",
                    value: "main-countdown:\(value)"
                )
            }
            .onChange(of: travelDetails) { oldValue, newValue in
                guard (oldValue == nil) != (newValue == nil) else { return }
                CountdownAnalytics.trackCapture(
                    "editor_field_changed",
                    value: "trip-details:\(newValue != nil)"
                )
            }
            .onChange(of: theme) { _, value in
                CountdownAnalytics.trackCapture(
                    "editor_field_changed",
                    value: "theme:\(value.rawValue)"
                )
            }
            .onChange(of: notificationSettings.cadence) { _, value in
                CountdownAnalytics.trackCapture(
                    "editor_field_changed",
                    value: "reminders:\(value.rawValue)"
                )
            }
            .onChange(of: notificationSettings.customIntervalDays) { _, value in
                CountdownAnalytics.trackCapture(
                    "editor_field_changed",
                    value: "reminder-interval:\(value)"
                )
            }
            .alert("Couldn’t save countdown", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK") {
                    CountdownAnalytics.trackClick(
                        "editor_error_acknowledged"
                    )
                    errorMessage = nil
                }
            } message: {
                Text(errorMessage ?? "Please try again.")
            }
        }
    }

    @ViewBuilder
    private var tripDetailsEditor: some View {
        if travelDetails == nil {
            Button {
                CountdownAnalytics.trackClick(
                    "editor_trip_details_added"
                )
                hasTravelDetails.wrappedValue = true
            } label: {
                Label("Add flight and stay details", systemImage: "airplane")
                    .foregroundStyle(.primary)
                    .fullWidthTapTarget(minHeight: 48, alignment: .leading)
            }
            .accessibilityIdentifier("editor-add-trip-details")
        } else {
            if travelDetails?.flightsArePredicted == true {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "apple.intelligence")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.orange)
                        .frame(width: 34, height: 34)
                        .background(.orange.opacity(0.14), in: .circle)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Pinyata predicted these flights")
                            .font(.countdown(.subheadline, weight: .bold))
                        Text("Check or update them before you travel.")
                            .font(.countdown(.caption))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 3)
                .accessibilityIdentifier("editor-predicted-flight-warning")
            }

            tripRouteEditor

            tripSelectorButton(
                title: "Outbound flight",
                value: travelDetails?.flightText ?? "Choose flight",
                systemImage: "airplane.departure",
                identifier: "editor-outbound-flight-selector"
            ) {
                presentFlightPicker(for: .outbound)
            }

            if endDate != nil || hasReturnFlightDetails {
                tripSelectorButton(
                    title: "Return flight",
                    value: travelDetails?.returnFlightText ?? "Choose flight",
                    systemImage: "airplane.arrival",
                    identifier: "editor-return-flight-selector"
                ) {
                    presentFlightPicker(for: .return)
                }
            }

            tripSelectorButton(
                title: "Staying",
                value: travelDetails?.destinationText ?? "Choose hotel or destination",
                systemImage: "bed.double.fill",
                identifier: "editor-trip-staying-selector"
            ) {
                showsDestinationPicker = true
            }

            Button(role: .destructive) {
                CountdownAnalytics.trackClick(
                    "editor_trip_details_removed"
                )
                hasTravelDetails.wrappedValue = false
            } label: {
                Label("Remove trip details", systemImage: "trash")
                    .foregroundStyle(.red)
                    .fullWidthTapTarget(minHeight: 44, alignment: .leading)
            }
            .accessibilityIdentifier("editor-remove-trip-details")
        }
    }

    private var tripRouteEditor: some View {
        Group {
            tripSelectorButton(
                title: "Flying from",
                value: airportDisplay(
                    code: travelDetails?.departureAirport ?? ""
                ),
                systemImage: "airplane.departure",
                identifier: "editor-departure-airport-selector"
            ) {
                showsDepartureAirportPicker = true
            }

            tripSelectorButton(
                title: "Flying to",
                value: airportDisplay(
                    code: travelDetails?.arrivalAirport ?? ""
                ),
                systemImage: "airplane.arrival",
                identifier: "editor-arrival-airport-selector"
            ) {
                presentFlightPicker(for: .outbound)
            }
        }
    }

    private func tripSelectorButton(
        title: String,
        value: String,
        systemImage: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(.primary)
                    .frame(width: 24)
                Text(title)
                Spacer(minLength: 12)
                Text(value)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .font(.countdown(.body))
            .foregroundStyle(.primary)
            .fullWidthTapTarget(minHeight: 48, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private var hasReturnFlightDetails: Bool {
        guard let travelDetails else { return false }
        return travelDetails.returnAirline?.isEmpty == false
            || travelDetails.returnFlightNumber?.isEmpty == false
    }

    private var tripDepartureDate: Binding<Date> {
        Binding {
            targetDate
        } set: { date in
            let changedDay = !Calendar.current.isDate(
                date,
                inSameDayAs: targetDate
            )
            targetDate = date
            if changedDay {
                clearOutboundFlight(preservingRoute: true)
                clearReturnFlight()
            }
        }
    }

    private var tripReturnDate: Binding<Date> {
        Binding {
            endDate ?? targetDate
        } set: { date in
            let changedDay = endDate.map {
                !Calendar.current.isDate(date, inSameDayAs: $0)
            } ?? true
            endDate = date
            if changedDay {
                clearReturnFlight()
            }
        }
    }

    private func airportDisplay(code: String) -> String {
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        guard !code.isEmpty else { return "Choose airport" }
        guard let airport = TravelAirport.all.first(where: { $0.code == code }) else {
            return code
        }
        return "\(airport.city) (\(airport.code))"
    }

    private func applyDepartureAirport(_ airport: TravelAirport) {
        guard travelDetails != nil else { return }
        let previous = travelDetails?.departureAirport.uppercased()
        travelDetails?.departureAirport = airport.code
        travelDetails?.flightsArePredicted = false
        if previous != airport.code {
            travelDetails?.arrivalAirport = ""
            clearOutboundFlight(preservingRoute: true)
            clearReturnFlight()
        }
        CountdownAnalytics.trackCapture(
            "editor_departure_airport_selected",
            value: airport.code
        )
    }

    private func presentFlightPicker(for leg: TripFlightLeg) {
        guard let travelDetails else { return }
        let departure = travelDetails.departureAirport
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        guard !departure.isEmpty else {
            showsDepartureAirportPicker = true
            return
        }

        switch leg {
        case .outbound:
            flightPickerRequest = EditorFlightPickerRequest(
                leg: .outbound,
                origin: departure,
                destination: nil,
                date: targetDate,
                currentReference: travelDetails.flightReference
            )
        case .return:
            let arrival = travelDetails.arrivalAirport
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
            guard !arrival.isEmpty else {
                presentFlightPicker(for: .outbound)
                return
            }
            guard let endDate else { return }
            flightPickerRequest = EditorFlightPickerRequest(
                leg: .return,
                origin: arrival,
                destination: departure,
                date: endDate,
                currentReference: travelDetails.inboundFlightReference
            )
        }
    }

    private func applyFlight(_ flight: PublicFlight, leg: TripFlightLeg) {
        guard travelDetails != nil else { return }
        switch leg {
        case .outbound:
            let previousArrival = travelDetails?.arrivalAirport
            travelDetails?.departureAirport = flight.departure.airportIATA
            travelDetails?.arrivalAirport = flight.arrival.airportIATA
            travelDetails?.airline = flight.flight.carrier.name
            travelDetails?.flightNumber = flight.displayNumber
            travelDetails?.flightReference = flight.flight.reference
            if previousArrival != flight.arrival.airportIATA {
                clearReturnFlight()
            }
            if let departure = flight.departureDateValue {
                targetDate = departure
                includesTime = true
            }
        case .return:
            travelDetails?.returnAirline = flight.flight.carrier.name
            travelDetails?.returnFlightNumber = flight.displayNumber
            travelDetails?.inboundFlightReference = flight.flight.reference
        }
        travelDetails?.flightsArePredicted = false
        CountdownAnalytics.trackCapture(
            "editor_flight_selected",
            value: "\(leg.recentDirection):\(flight.displayNumber)"
        )
    }

    private func clearOutboundFlight(preservingRoute: Bool) {
        travelDetails?.airline = ""
        travelDetails?.flightNumber = ""
        travelDetails?.flightReference = nil
        travelDetails?.flightsArePredicted = false
        if !preservingRoute {
            travelDetails?.arrivalAirport = ""
        }
    }

    private func clearReturnFlight() {
        travelDetails?.returnAirline = nil
        travelDetails?.returnFlightNumber = nil
        travelDetails?.inboundFlightReference = nil
        travelDetails?.flightsArePredicted = false
    }

    private var currentPhotoData: Data? {
        if removesPhoto { return nil }
        return newPhotoData ?? existingImageData
    }

    private var currentDraftEvent: CountdownEvent {
        let original = store.event(id: eventID)
        return CountdownEvent(
            id: eventID,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            targetDate: includesTime && category != .birthday
                ? targetDate
                : Calendar.current.startOfDay(for: targetDate),
            endDate: category == .holiday
                ? endDate.map { Calendar.current.startOfDay(for: $0) }
                : nil,
            includesTime: includesTime && category != .birthday,
            category: category,
            theme: theme,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            imageFilename: originalImageFilename,
            countdownImageCrop: removesPhoto ? nil : countdownImageCrop,
            widgetImageCrop: removesPhoto ? nil : widgetImageCrop,
            isFeatured: isFeatured,
            createdAt: createdAt,
            recurrence: category == .birthday || repeatsYearly ? .yearly : nil,
            travelDetails: category == .holiday ? travelDetails : nil,
            notificationSettings: notificationSettings,
            holidayExtrasTripID: category == .holiday ? original?.holidayExtrasTripID : nil,
            holidayExtrasAccountEmail: category == .holiday ? original?.holidayExtrasAccountEmail : nil,
            holidayExtrasLinkedAt: category == .holiday ? original?.holidayExtrasLinkedAt : nil
        )
    }

    private func applyMagicDraft(_ draft: PinyataMagicDraft) {
        do {
            let updated = try draft.event(preserving: currentDraftEvent)
            title = updated.title
            targetDate = updated.targetDate
            endDate = updated.endDate
            includesTime = updated.includesTime
            repeatsYearly = updated.repeatsYearly
            category = updated.category
            theme = updated.theme
            note = updated.note
            travelDetails = updated.travelDetails
            notificationSettings = updated.notificationSettings ?? .off
        } catch {
            CountdownAnalytics.trackError(
                code: "pinyata-magic-apply-failed",
                component: "editor"
            )
            errorMessage = error.localizedDescription
        }
    }

    private var hasEndDate: Binding<Bool> {
        Binding {
            endDate != nil
        } set: { enabled in
            if enabled {
                endDate = Calendar.current.date(byAdding: .day, value: 7, to: targetDate) ?? targetDate
            } else {
                endDate = nil
                travelDetails?.returnAirline = nil
                travelDetails?.returnFlightNumber = nil
                travelDetails?.inboundFlightReference = nil
            }
        }
    }

    private var hasTravelDetails: Binding<Bool> {
        Binding {
            travelDetails != nil
        } set: { enabled in
            if enabled, travelDetails == nil {
                travelDetails = TravelDetails(
                    departureAirport: "",
                    arrivalAirport: "",
                    airline: "",
                    flightNumber: "",
                    finalDestination: nil
                )
            } else if !enabled {
                travelDetails = nil
            }
        }
    }

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(
                bySettingHour: notificationSettings.hour,
                minute: notificationSettings.minute,
                second: 0,
                of: .now
            ) ?? .now
        } set: { date in
            let components = Calendar.current.dateComponents([.hour, .minute], from: date)
            notificationSettings.hour = components.hour ?? 9
            notificationSettings.minute = components.minute ?? 0
            CountdownAnalytics.trackCapture(
                "editor_field_changed",
                value: "reminder-time"
            )
        }
    }

    @MainActor
    private func save() async {
        if notificationSettings.isEnabled {
            let granted = await LocalNotificationService.shared.requestAuthorization()
            guard granted else {
                CountdownAnalytics.trackAutomatic(
                    "reminder_permission_denied",
                    value: category.rawValue
                )
                errorMessage = "Notifications are disabled. Enable them in Settings, or set reminders to Off."
                return
            }
            CountdownAnalytics.trackAutomatic(
                "reminder_permission_granted",
                value: category.rawValue
            )
        }

        let event = CountdownEvent(
            id: eventID,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            targetDate: includesTime && category != .birthday
                ? targetDate
                : Calendar.current.startOfDay(for: targetDate),
            endDate: category == .holiday ? endDate.map { Calendar.current.startOfDay(for: $0) } : nil,
            includesTime: includesTime,
            category: category,
            theme: theme,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            imageFilename: originalImageFilename,
            countdownImageCrop: removesPhoto ? nil : countdownImageCrop,
            widgetImageCrop: removesPhoto ? nil : widgetImageCrop,
            isFeatured: isFeatured,
            createdAt: createdAt,
            recurrence: category == .birthday || repeatsYearly ? .yearly : nil,
            travelDetails: category == .holiday ? travelDetails : nil,
            notificationSettings: notificationSettings,
            holidayExtrasTripID: category == .holiday
                ? store.event(id: eventID)?.holidayExtrasTripID
                : nil,
            holidayExtrasAccountEmail: category == .holiday
                ? store.event(id: eventID)?.holidayExtrasAccountEmail
                : nil,
            holidayExtrasLinkedAt: category == .holiday
                ? store.event(id: eventID)?.holidayExtrasLinkedAt
                : nil
        )

        do {
            try store.save(event, newImageData: newPhotoData, removesExistingImage: removesPhoto)
            CountdownAnalytics.trackCountdownEdited(event)
            dismiss()
        } catch {
            CountdownAnalytics.trackError(
                code: "save-failed",
                component: "countdown"
            )
            errorMessage = error.localizedDescription
        }
    }

    private func deleteEvent() {
        guard let event = store.event(id: eventID) else {
            dismiss()
            return
        }
        store.delete(event)
        dismiss()
    }
}

private struct EditorFlightPickerRequest: Identifiable {
    let id = UUID()
    let leg: TripFlightLeg
    let origin: String
    let destination: String?
    let date: Date
    let currentReference: String?
}

private struct EditorAirportPicker: View {
    @Environment(\.dismiss) private var dismiss

    let selectedCode: String
    let onSelect: (TravelAirport) -> Void

    @State private var searchText = ""

    private var airports: [TravelAirport] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return TravelAirport.all }
        return TravelAirport.all.filter {
            $0.code.localizedCaseInsensitiveContains(query)
                || $0.name.localizedCaseInsensitiveContains(query)
                || $0.city.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List(airports) { airport in
                Button {
                    CountdownAnalytics.trackClick(
                        "editor_airport_result_tapped",
                        value: airport.code
                    )
                    onSelect(airport)
                    dismiss()
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "airplane.departure")
                            .foregroundStyle(Color.pinyataPurple)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(airport.city) (\(airport.code))")
                                .font(.countdown(.body, weight: .semibold))
                            Text(airport.name)
                                .font(.countdown(.caption))
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 8)

                        if airport.code.caseInsensitiveCompare(selectedCode) == .orderedSame {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.pinyataPurple)
                        }
                    }
                    .foregroundStyle(.primary)
                    .fullWidthTapTarget(minHeight: 54, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("editor-airport-\(airport.code)")
            }
            .searchable(text: $searchText, prompt: "Airport or city")
            .navigationTitle("Flying from")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    dismissButton
                }
            }
            .overlay {
                if airports.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .onAppear {
                CountdownAnalytics.trackAutomatic(
                    "editor_airport_picker_presented"
                )
            }
        }
        .presentationDetents([.large])
        .presentationBackground(.ultraThinMaterial)
    }

    private var dismissButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .bold))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }
}

private struct EditorFlightPicker: View {
    @Environment(\.dismiss) private var dismiss

    let request: EditorFlightPickerRequest
    let onSelect: (PublicFlight) -> Void

    @State private var flights: [PublicFlight] = []
    @State private var searchText = ""
    @State private var isLoading = true
    @State private var errorMessage: String?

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
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CountdownGridBackdrop()
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        routeSummary

                        if isLoading {
                            VStack(spacing: 12) {
                                ProgressView()
                                Text(request.leg.loadingTitle)
                                    .font(.countdown(.subheadline))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 64)
                        } else if let errorMessage {
                            ContentUnavailableView {
                                Label(
                                    "Flight lookup unavailable",
                                    systemImage: "airplane.circle"
                                )
                            } description: {
                                Text(errorMessage)
                            } actions: {
                                Button("Try again") {
                                    CountdownAnalytics.trackClick(
                                        "editor_flight_lookup_retried",
                                        value: request.leg.recentDirection
                                    )
                                    Task { await loadFlights() }
                                }
                                .buttonStyle(.glassProminent)
                                .tint(.pinyataPurple)
                            }
                            .padding(.vertical, 30)
                        } else if filteredFlights.isEmpty {
                            ContentUnavailableView(
                                searchText.isEmpty ? "No flights found" : "No matching flights",
                                systemImage: "airplane.slash",
                                description: Text(
                                    searchText.isEmpty
                                        ? "Check the airport and date, then try again."
                                        : "Try an airline, flight number, time, or destination."
                                )
                            )
                            .padding(.vertical, 30)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredFlights.prefix(40)) { flight in
                                    Button {
                                        CountdownAnalytics.trackClick(
                                            "editor_flight_result_tapped",
                                            value: "\(request.leg.recentDirection):\(flight.displayNumber)"
                                        )
                                        onSelect(flight)
                                        dismiss()
                                    } label: {
                                        FlightResultCard(
                                            flight: flight,
                                            leg: request.leg,
                                            isSelected: flight.flight.reference
                                                == request.currentReference
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier(
                                        "editor-flight-result-\(flight.displayNumber)"
                                    )
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle(
                request.leg == .outbound
                    ? "Choose outbound flight"
                    : "Choose return flight"
            )
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $searchText,
                prompt: "Airline, flight, time or destination"
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    dismissButton
                }
            }
            .task(id: request.id) {
                await loadFlights()
            }
            .onAppear {
                CountdownAnalytics.trackAutomatic(
                    "editor_flight_picker_presented",
                    value: request.leg.recentDirection
                )
            }
        }
        .presentationDetents([.large])
        .presentationBackground(.ultraThinMaterial)
    }

    private var routeSummary: some View {
        HStack(spacing: 10) {
            Image(systemName: request.leg == .outbound
                ? "airplane.departure"
                : "airplane.arrival")
                .foregroundStyle(Color.pinyataPurple)
            Text(routeSummaryText)
                .font(.countdown(.subheadline, weight: .semibold))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    private var routeSummaryText: String {
        let route = request.destination.map {
            "\(request.origin) → \($0)"
        } ?? "From \(request.origin)"
        return "\(route) · \(request.date.formatted(date: .abbreviated, time: .omitted))"
    }

    private var dismissButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .bold))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }

    private func loadFlights() async {
        isLoading = true
        errorMessage = nil
        do {
            flights = try await PublicTravelAPI.shared.searchFlights(
                origin: request.origin,
                destination: request.destination,
                departureDate: request.date
            )
            CountdownAnalytics.trackAutomatic(
                "editor_flight_lookup_completed",
                value: "\(request.leg.recentDirection):\(flights.count)"
            )
        } catch {
            CountdownAnalytics.trackError(
                code: "editor-flight-search-failed",
                component: "flight-lookup",
                supplier: "travel-api"
            )
            errorMessage = "Check your connection and try again."
        }
        isLoading = false
    }
}

private struct EditorDestinationPicker: View {
    @Environment(\.dismiss) private var dismiss

    let airport: String
    let initialValue: String
    let onSelect: (String) -> Void

    @State private var query: String
    @State private var results: [PublicDestination] = []
    @State private var isLoading = false

    init(
        airport: String,
        initialValue: String,
        onSelect: @escaping (String) -> Void
    ) {
        self.airport = airport
        self.initialValue = initialValue
        self.onSelect = onSelect
        _query = State(initialValue: initialValue)
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            List {
                if isLoading {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Finding places…")
                            .foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 48)
                }

                if !trimmedQuery.isEmpty,
                   !results.contains(where: {
                       $0.displayName.caseInsensitiveCompare(trimmedQuery) == .orderedSame
                   }) {
                    destinationButton(
                        title: trimmedQuery,
                        subtitle: "Use this hotel or destination",
                        systemImage: "text.cursor"
                    ) {
                        select(trimmedQuery, source: "typed")
                    }
                    .accessibilityIdentifier("editor-destination-use-entry")
                }

                ForEach(Array(results.enumerated()), id: \.offset) { _, result in
                    destinationButton(
                        title: result.displayName,
                        subtitle: result.driveMinutes.map {
                            "About \($0) min from the airport"
                        },
                        systemImage: "mappin.and.ellipse"
                    ) {
                        select(result.displayName, source: "result")
                    }
                    .accessibilityIdentifier(
                        "editor-destination-result-\(result.stableID)"
                    )
                }

                if !initialValue.isEmpty {
                    Button(role: .destructive) {
                        select("", source: "removed")
                    } label: {
                        Label("Remove stay", systemImage: "trash")
                            .foregroundStyle(.red)
                            .fullWidthTapTarget(minHeight: 48, alignment: .leading)
                    }
                    .accessibilityIdentifier("editor-destination-remove")
                }
            }
            .searchable(text: $query, prompt: "Hotel, resort, city or place")
            .navigationTitle("Where are you staying?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    dismissButton
                }
            }
            .task(id: query) {
                await loadDestinations()
            }
            .onAppear {
                CountdownAnalytics.trackAutomatic(
                    "editor_destination_picker_presented"
                )
            }
        }
        .presentationDetents([.large])
        .presentationBackground(.ultraThinMaterial)
    }

    private func destinationButton(
        title: String,
        subtitle: String?,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .foregroundStyle(Color.pinyataPurple)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.countdown(.body, weight: .semibold))
                    if let subtitle {
                        Text(subtitle)
                            .font(.countdown(.caption))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.primary)
            .fullWidthTapTarget(minHeight: 54, alignment: .leading)
        }
        .buttonStyle(.plain)
    }

    private var dismissButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .bold))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }

    private func select(_ value: String, source: String) {
        CountdownAnalytics.trackClick(
            "editor_destination_selected",
            value: source
        )
        onSelect(value)
        dismiss()
    }

    private func loadDestinations() async {
        guard !airport.isEmpty else {
            results = []
            isLoading = false
            return
        }
        isLoading = true
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        results = await PublicTravelAPI.shared.searchDestinations(
            airport: airport,
            query: trimmedQuery
        )
        CountdownAnalytics.trackAutomatic(
            "editor_destination_lookup_completed",
            value: String(results.count)
        )
        isLoading = false
    }
}
