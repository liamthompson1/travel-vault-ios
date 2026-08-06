import SwiftUI

enum HolidayExtrasAppLink {
    static let appStoreURL = URL(
        string: "https://apps.apple.com/gb/app/holiday-extras-heha-smart-app/id783591488"
    )!

    static func tripURL(id: String) -> URL? {
        let id = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return nil }

        var components = URLComponents()
        components.scheme = "heha"
        components.host = "trips"
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        guard let encodedID = id.addingPercentEncoding(withAllowedCharacters: allowed) else {
            return nil
        }
        components.percentEncodedPath = "/\(encodedID)"
        return components.url
    }
}

struct HolidayExtrasAccountConnectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("holidayExtrasAccountEmail") private var savedEmail = ""

    let event: CountdownEvent
    let purpose: HolidayExtrasAccountPurpose
    let onConnected: @MainActor (_ email: String, _ idToken: String) async throws -> Void

    @State private var email: String

    init(
        event: CountdownEvent,
        purpose: HolidayExtrasAccountPurpose,
        onConnected: @escaping @MainActor (
            _ email: String,
            _ idToken: String
        ) async throws -> Void
    ) {
        self.event = event
        self.purpose = purpose
        self.onConnected = onConnected
        _email = State(initialValue: event.holidayExtrasAccountEmail ?? "")
    }

    var body: some View {
        NavigationStack {
            HolidayExtrasAccountStep(
                email: $email,
                purpose: purpose,
                onSkip: nil,
                onBegin: begin,
                onRequestCode: requestCode,
                onVerifyCode: verifyCode,
                onPassword: signInWithPassword
            )
            .navigationTitle(
                purpose == .openTrip ? "Connect Holiday Extras" : "Add to Holiday Extras"
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        CountdownAnalytics.trackClick(
                            "holiday_extras_connection_cancelled",
                            value: purpose.analyticsValue
                        )
                        dismiss()
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .onAppear {
            if email.isEmpty {
                email = savedEmail
            }
        }
    }

    @MainActor
    private func begin(_ value: String) async throws -> HolidayExtrasAccountOutcome {
        let email = HolidayExtrasAccountService.normalized(value)
        if let idToken = await HolidayExtrasAuthSession.shared.idToken(for: email) {
            CountdownAnalytics.trackAutomatic(
                "holiday_extras_account_result",
                value: "cached-session"
            )
            try await finish(email: email, idToken: idToken)
            return .completed
        }

        switch try await HolidayExtrasAccountService.shared.createOrConnect(email: email) {
        case .created(let firebaseCustomToken):
            CountdownAnalytics.trackCustomerState(.recognisedWithAccount)
            CountdownAnalytics.trackAutomatic(
                "holiday_extras_account_result",
                value: "created"
            )
            CountdownAnalytics.trackCompletion(.holidayExtrasAccountCreated)
            let idToken = try await HolidayExtrasAuthSession.shared.signIn(
                email: email,
                firebaseCustomToken: firebaseCustomToken
            )
            try await finish(email: email, idToken: idToken)
            return .completed

        case .existing(let otpAlreadyRequested):
            CountdownAnalytics.trackCustomerState(.recognisedWithAccount)
            CountdownAnalytics.trackAutomatic(
                "holiday_extras_account_result",
                value: otpAlreadyRequested
                    ? "existing-code-ready"
                    : "existing"
            )
            if otpAlreadyRequested {
                return .verificationRequired(phoneEnding: nil)
            }
            return try await requestCode(email)
        }
    }

    @MainActor
    private func requestCode(_ value: String) async throws -> HolidayExtrasAccountOutcome {
        let email = HolidayExtrasAccountService.normalized(value)
        do {
            let phoneEnding = try await HolidayExtrasAccountService.shared.requestOTP(email: email)
            CountdownAnalytics.trackAutomatic(
                "holiday_extras_otp_request_succeeded",
                value: "initial"
            )
            CountdownAnalytics.trackCompletion(.holidayExtrasOTPRequested)
            return .verificationRequired(phoneEnding: phoneEnding)
        } catch HolidayExtrasAccountError.verificationUnavailable {
            return .passwordRequired
        }
    }

    @MainActor
    private func verifyCode(_ value: String, code: String) async throws {
        let email = HolidayExtrasAccountService.normalized(value)
        let customToken = try await HolidayExtrasAccountService.shared.verifyOTP(
            email: email,
            code: code
        )
        let idToken = try await HolidayExtrasAuthSession.shared.signIn(
            email: email,
            firebaseCustomToken: customToken
        )
        try await finish(email: email, idToken: idToken)
    }

    @MainActor
    private func signInWithPassword(_ value: String, password: String) async throws {
        let email = HolidayExtrasAccountService.normalized(value)
        let customToken = try await HolidayExtrasAccountService.shared.signInWithPassword(
            email: email,
            password: password
        )
        let idToken = try await HolidayExtrasAuthSession.shared.signIn(
            email: email,
            firebaseCustomToken: customToken
        )
        try await finish(email: email, idToken: idToken)
    }

    @MainActor
    private func finish(email: String, idToken: String) async throws {
        try await onConnected(email, idToken)
        savedEmail = email
        dismiss()
    }
}

struct HolidayExtrasTripActionButton: View {
    let isLinked: Bool
    let isWorking: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                HStack(spacing: 10) {
                    Image("logo-pinata")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 34, height: 34)
                        .accessibilityHidden(true)

                    Text(isLinked ? "Open in Holiday Extras" : "Add to Holiday Extras")
                        .font(CountdownActionButtonMetrics.labelFont)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(.white)
            .fullWidthTapTarget(
                minHeight: CountdownActionButtonMetrics.height
            )
            .overlay(alignment: .trailing) {
                if isWorking {
                    ProgressView()
                        .tint(.white)
                        .frame(width: 28, height: 28)
                        .padding(.trailing, 10)
                }
            }
        }
        .buttonStyle(.glass)
        .disabled(isWorking)
        .accessibilityLabel(
            isLinked ? "Open trip in Holiday Extras" : "Add trip to Holiday Extras"
        )
        .accessibilityIdentifier(
            isLinked ? "holiday-extras-open-trip" : "holiday-extras-add-trip"
        )
    }
}
