import PhotosUI
import SwiftUI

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
    @State private var removesPhoto = false
    @State private var errorMessage: String?
    @State private var showsDeleteConfirmation = false

    init(event: CountdownEvent, existingImageData: Data?) {
        eventID = event.id
        createdAt = event.createdAt
        originalImageFilename = event.imageFilename
        self.existingImageData = existingImageData
        _title = State(initialValue: event.title)
        _targetDate = State(initialValue: event.nextTargetDate())
        _endDate = State(initialValue: event.nextEndDate())
        _includesTime = State(initialValue: event.category == .birthday ? false : event.includesTime)
        _repeatsYearly = State(initialValue: event.repeatsYearly)
        _category = State(initialValue: event.category)
        _theme = State(initialValue: event.theme)
        _note = State(initialValue: event.note)
        _isFeatured = State(initialValue: event.isFeatured)
        _travelDetails = State(initialValue: event.travelDetails)
        _notificationSettings = State(initialValue: event.notificationSettings ?? .off)
    }

    var body: some View {
        let hasCurrentPhoto = currentPhotoData != nil

        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $title)
                    Picker("Type", selection: $category) {
                        ForEach(EventCategory.allCases, id: \.self) { category in
                            Label(category.title, systemImage: category.systemImage).tag(category)
                        }
                    }
                    DatePicker("Date", selection: $targetDate, in: Date.distantPast..., displayedComponents: .date)
                    if category == .birthday {
                        LabeledContent("Time", value: "Midday")
                            .accessibilityIdentifier("birthday-time-default")
                    } else {
                        Toggle("Use a specific time", isOn: $includesTime)
                        if includesTime {
                            DatePicker("Time", selection: $targetDate, displayedComponents: .hourAndMinute)
                        }
                    }
                    if category == .holiday {
                        Toggle("Add a return date", isOn: hasEndDate)
                        if let endDate {
                            DatePicker(
                                "Return",
                                selection: Binding(
                                    get: { endDate },
                                    set: { self.endDate = $0 }
                                ),
                                in: targetDate...,
                                displayedComponents: .date
                            )
                        }
                    }
                    if category == .birthday {
                        LabeledContent("Repeats", value: "Every year")
                            .accessibilityIdentifier("birthday-recurrence-default")
                    } else {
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
                    Section("Trip details") {
                        Toggle("Add trip details", isOn: hasTravelDetails)

                        if travelDetails != nil {
                            LabeledContent("From") {
                                TextField("Airport code", text: travelField(\.departureAirport))
                                    .textInputAutocapitalization(.characters)
                                    .autocorrectionDisabled()
                                    .multilineTextAlignment(.trailing)
                            }
                            LabeledContent("To") {
                                TextField("Airport code", text: travelField(\.arrivalAirport))
                                    .textInputAutocapitalization(.characters)
                                    .autocorrectionDisabled()
                                    .multilineTextAlignment(.trailing)
                            }
                            LabeledContent("Airline") {
                                TextField("Optional", text: travelField(\.airline))
                                    .multilineTextAlignment(.trailing)
                            }
                            LabeledContent("Flight") {
                                TextField("Optional", text: travelField(\.flightNumber))
                                    .textInputAutocapitalization(.characters)
                                    .autocorrectionDisabled()
                                    .multilineTextAlignment(.trailing)
                            }
                            LabeledContent("Return airline") {
                                TextField("Optional", text: optionalTravelField(\.returnAirline))
                                    .multilineTextAlignment(.trailing)
                            }
                            LabeledContent("Return flight") {
                                TextField("Optional", text: optionalTravelField(\.returnFlightNumber))
                                    .textInputAutocapitalization(.characters)
                                    .autocorrectionDisabled()
                                    .multilineTextAlignment(.trailing)
                            }
                            LabeledContent("Staying") {
                                TextField("Destination", text: destinationField)
                                    .multilineTextAlignment(.trailing)
                            }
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
                    }

                    if currentPhotoData != nil {
                        Button(role: .destructive) {
                            newPhotoData = nil
                            removesPhoto = true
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
                        showsDeleteConfirmation = true
                    } label: {
                        Label("Delete countdown", systemImage: "trash")
                            .fullWidthTapTarget(minHeight: 48, alignment: .leading)
                    }
                    .accessibilityIdentifier("delete-countdown-button")
                }
            }
            .navigationTitle("Edit countdown")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .fontWeight(.semibold)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .task(id: selectedPhoto) {
                guard let selectedPhoto else { return }
                newPhotoData = try? await selectedPhoto.loadTransferable(type: Data.self)
                if newPhotoData != nil { removesPhoto = false }
            }
            .onChange(of: targetDate) { _, newTargetDate in
                guard let endDate, endDate < newTargetDate else { return }
                self.endDate = Calendar.current.date(byAdding: .day, value: 7, to: newTargetDate)
                    ?? newTargetDate
            }
            .onChange(of: category) { _, newCategory in
                guard newCategory == .birthday else { return }
                includesTime = false
                repeatsYearly = true
                endDate = nil
                travelDetails = nil
            }
            .alert("Couldn’t save countdown", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) { Button("OK") { errorMessage = nil } } message: {
                Text(errorMessage ?? "Please try again.")
            }
            .confirmationDialog(
                "Delete this countdown?",
                isPresented: $showsDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete countdown", role: .destructive) { deleteEvent() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This can’t be undone.")
            }
        }
    }

    private var currentPhotoData: Data? {
        if removesPhoto { return nil }
        return newPhotoData ?? existingImageData
    }

    private var hasEndDate: Binding<Bool> {
        Binding {
            endDate != nil
        } set: { enabled in
            if enabled {
                endDate = Calendar.current.date(byAdding: .day, value: 7, to: targetDate) ?? targetDate
            } else {
                endDate = nil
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

    private func travelField(_ keyPath: WritableKeyPath<TravelDetails, String>) -> Binding<String> {
        Binding {
            travelDetails?[keyPath: keyPath] ?? ""
        } set: { value in
            guard travelDetails != nil else { return }
            travelDetails?[keyPath: keyPath] = value
        }
    }

    private func optionalTravelField(
        _ keyPath: WritableKeyPath<TravelDetails, String?>
    ) -> Binding<String> {
        Binding {
            travelDetails?[keyPath: keyPath] ?? ""
        } set: { value in
            guard travelDetails != nil else { return }
            travelDetails?[keyPath: keyPath] = value.isEmpty ? nil : value
        }
    }

    private var destinationField: Binding<String> {
        Binding {
            travelDetails?.finalDestination ?? ""
        } set: { value in
            guard travelDetails != nil else { return }
            travelDetails?.finalDestination = value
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
        }
    }

    @MainActor
    private func save() async {
        if notificationSettings.isEnabled {
            let granted = await LocalNotificationService.shared.requestAuthorization()
            guard granted else {
                errorMessage = "Notifications are disabled. Enable them in Settings, or set reminders to Off."
                return
            }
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
            isFeatured: isFeatured,
            createdAt: createdAt,
            recurrence: category == .birthday || repeatsYearly ? .yearly : nil,
            travelDetails: category == .holiday ? travelDetails : nil,
            notificationSettings: notificationSettings
        )

        do {
            try store.save(event, newImageData: newPhotoData, removesExistingImage: removesPhoto)
            dismiss()
        } catch {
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
