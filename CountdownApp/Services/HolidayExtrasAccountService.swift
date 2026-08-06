import Foundation

actor HolidayExtrasAccountService {
    enum Result: Equatable, Sendable {
        case created(firebaseCustomToken: String)
        case existing(otpAlreadyRequested: Bool)
    }

    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let shared = HolidayExtrasAccountService()

    private let endpoint: URL?
    private let apiKey: String
    private let transport: Transport

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 25
        configuration.httpCookieStorage = HTTPCookieStorage()
        let session = URLSession(configuration: configuration)

        endpoint = Self.bundleURL(for: "TRAVELLER_URL")
        apiKey = Bundle.main.object(forInfoDictionaryKey: "TRAVELLER_KEY") as? String ?? ""
        transport = { request in
            try await session.data(for: request)
        }
    }

    init(endpoint: URL, apiKey: String, transport: @escaping Transport) {
        self.endpoint = endpoint
        self.apiKey = apiKey
        self.transport = transport
    }

    func createOrConnect(email: String) async throws -> Result {
        let email = Self.normalized(email)
        guard Self.isValid(email) else {
            throw HolidayExtrasAccountError.invalidEmail
        }

#if DEBUG
        if Self.isUITestMode {
            if ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_HX_EXISTING"] == "1" {
                return .existing(otpAlreadyRequested: false)
            }
            return .created(firebaseCustomToken: "ui-test-custom-token")
        }
#endif

        let hintsRequest = try makeRequest(
            query: Self.accountHintsQuery,
            variables: EmailVariables(email: email)
        )
        let hints: AccountHintsGraphQLResponse = try await perform(
            hintsRequest,
            operation: "account-hints"
        )
        try throwFirstGraphQLError(hints.errors)
        guard let accountHints = hints.data?.accountHintsForEmailAddress else {
            throw HolidayExtrasAccountError.invalidResponse
        }
        if accountHints.hasAccount {
            return .existing(
                otpAlreadyRequested: accountHints.otpStatus?.otpRequested == true
            )
        }

        // The production auth service creates a password-backed account and then
        // signs in with that password. This avoids relying on the account-creation
        // response to contain an immediately usable Firebase token.
        let generatedPassword = Self.generatedAccountPassword()
        let request = try makeRequest(
            query: Self.createAccountMutation,
            variables: CreateAccountVariables(email: email, password: generatedPassword)
        )
        let payload: AccountGraphQLResponse = try await perform(
            request,
            operation: "create-account"
        )

        if let token = payload.data?.createCustomerAccount?.firebaseToken,
           !token.isEmpty {
            return .created(firebaseCustomToken: token)
        }

        if payload.data?.createCustomerAccount != nil {
            let token = try await signInWithPassword(
                email: email,
                password: generatedPassword
            )
            return .created(firebaseCustomToken: token)
        }

        if let errors = payload.errors, errors.contains(where: Self.isExistingAccountError) {
            return .existing(otpAlreadyRequested: false)
        }

        try throwFirstGraphQLError(payload.errors)
        throw HolidayExtrasAccountError.invalidResponse
    }

    func requestOTP(email: String) async throws -> String? {
        let email = Self.normalized(email)
        guard Self.isValid(email) else {
            throw HolidayExtrasAccountError.invalidEmail
        }

#if DEBUG
        if Self.isUITestMode { return "42" }
#endif

        let request = try makeRequest(
            query: Self.generateOTPMutation,
            variables: OTPRequestVariables(email: email)
        )
        let payload: OTPGraphQLResponse = try await perform(
            request,
            operation: "request-otp"
        )
        try throwFirstGraphQLError(payload.errors)

        guard let result = payload.data?.generateOTPCode else {
            throw HolidayExtrasAccountError.invalidResponse
        }
        if result.smsError != nil, result.emailError != nil {
            throw HolidayExtrasAccountError.verificationUnavailable
        }
        return result.smsSentToContactNumberEnding
    }

    func verifyOTP(email: String, code: String) async throws -> String {
        let email = Self.normalized(email)
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValid(email) else {
            throw HolidayExtrasAccountError.invalidEmail
        }
        guard code.count == 6, code.allSatisfy(\.isNumber) else {
            throw HolidayExtrasAccountError.invalidVerificationCode
        }

#if DEBUG
        if Self.isUITestMode {
            guard code == "123456" else {
                throw HolidayExtrasAccountError.invalidVerificationCode
            }
            return "ui-test-custom-token"
        }
#endif

        let request = try makeRequest(
            query: Self.verifyOTPMutation,
            variables: OTPVerificationVariables(
                email: email,
                otp: code,
                language: "en",
                masterBrand: "HX",
                referrerUrl: "https://www.holidayextras.com",
                browser: "HEHA-iOS",
                operatingSystem: "iOS"
            )
        )
        let payload: SignInGraphQLResponse = try await perform(
            request,
            operation: "verify-otp"
        )
        if let errors = payload.errors, !errors.isEmpty {
            Self.logGraphQLErrors(errors, operation: "verify-otp")
            throw HolidayExtrasAccountError.invalidVerificationCode
        }

        guard payload.data?.signInCustomerWithOTP?.success == true,
              let token = payload.data?.signInCustomerWithOTP?.firebaseToken,
              !token.isEmpty else {
            throw HolidayExtrasAccountError.invalidVerificationCode
        }
        return token
    }

    func signInWithPassword(email: String, password: String) async throws -> String {
        let email = Self.normalized(email)
        guard Self.isValid(email) else {
            throw HolidayExtrasAccountError.invalidEmail
        }
        guard !password.isEmpty else {
            throw HolidayExtrasAccountError.invalidPassword
        }

#if DEBUG
        if Self.isUITestMode { return "ui-test-custom-token" }
#endif

        let request = try makeRequest(
            query: Self.passwordMutation,
            variables: PasswordVariables(
                email: email,
                password: password,
                language: "en",
                masterBrand: "HX",
                referrerUrl: "https://www.holidayextras.com",
                browser: "HEHA-iOS",
                operatingSystem: "iOS"
            )
        )
        let payload: SignInGraphQLResponse = try await perform(
            request,
            operation: "password-sign-in"
        )
        try throwFirstGraphQLError(payload.errors)

        guard payload.data?.signInCustomerWithEmailAndPassword?.success == true,
              let token = payload.data?.signInCustomerWithEmailAndPassword?.firebaseToken,
              !token.isEmpty else {
            throw HolidayExtrasAccountError.invalidPassword
        }
        return token
    }

    func createTrip(for event: CountdownEvent, idToken: String) async throws -> String {
        guard !idToken.isEmpty else { throw HolidayExtrasAccountError.authenticationRequired }

#if DEBUG
        if Self.isUITestMode { return "ui-test-trip-id" }
#endif

        var lastError: Error = HolidayExtrasAccountError.tripCreationFailed
        for attempt in 0..<3 {
            do {
                let request = try makeRequest(
                    query: Self.createTripMutation,
                    variables: TripVariables(trip: Self.tripInput(for: event)),
                    bearerToken: idToken
                )
                let payload: TripGraphQLResponse = try await perform(
                    request,
                    operation: "create-trip-attempt-\(attempt + 1)"
                )
                try throwFirstGraphQLError(payload.errors, operation: "create-trip")

                if let existingID = payload.data?.createTrip?.existingId, !existingID.isEmpty {
                    return existingID
                }
                if let trip = payload.data?.createTrip?.trip {
                    // Traveller's app-specific ID is eventually consistent in production and
                    // can be null immediately after creation. The opaque ID is available at
                    // once and is the fallback used by the main Holiday Extras iOS app.
                    if let nextID = trip.nextID, !nextID.isEmpty {
                        return nextID
                    }
                    if let rawID = trip.rawID, !rawID.isEmpty {
                        return rawID
                    }
                }
                throw HolidayExtrasAccountError.tripCreationFailed
            } catch {
                lastError = error
                guard attempt < 2, Self.isRetryableTripError(error) else { throw error }
                Self.debugLog("Traveller create-trip retry \(attempt + 1)")
                try await Task.sleep(for: .milliseconds(attempt == 0 ? 500 : 1_000))
            }
        }
        throw lastError
    }

    func userExternalID(idToken: String) async throws -> String {
        guard !idToken.isEmpty else {
            throw HolidayExtrasAccountError.authenticationRequired
        }

#if DEBUG
        if Self.isUITestMode { return "ui-test-user-ext-id" }
#endif

        let request = try makeRequest(
            query: Self.travellerIdentityQuery,
            variables: EmptyVariables(),
            bearerToken: idToken
        )
        let payload: TravellerIdentityGraphQLResponse = try await perform(
            request,
            operation: "get-traveller-identity"
        )
        try throwFirstGraphQLError(
            payload.errors,
            operation: "get-traveller-identity"
        )
        guard let rawUserExternalID = payload.data?.viewer?.userExtId else {
            throw HolidayExtrasAccountError.invalidResponse
        }
        let userExternalID = rawUserExternalID
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !userExternalID.isEmpty else {
            throw HolidayExtrasAccountError.invalidResponse
        }
        return userExternalID
    }

    func mobileAppDeepLink(forTripID tripID: String, idToken: String) async throws -> URL {
        let tripID = tripID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tripID.isEmpty else { throw HolidayExtrasAccountError.invalidResponse }
        guard !idToken.isEmpty else { throw HolidayExtrasAccountError.authenticationRequired }

#if DEBUG
        if Self.isUITestMode {
            return URL(string: "heha://trips/\(tripID)")!
        }
#endif

        let request = try makeRequest(
            query: Self.mobileAppDeepLinkQuery,
            variables: MobileAppDeepLinkVariables(
                tripID: tripID,
                launchID: UUID().uuidString
            ),
            bearerToken: idToken
        )
        let payload: MobileAppDeepLinkGraphQLResponse = try await perform(
            request,
            operation: "mobile-app-deep-link"
        )
        try throwFirstGraphQLError(payload.errors, operation: "mobile-app-deep-link")

        guard let value = payload.data?.mobileAppDeepLink,
              let url = URL(string: value),
              url.scheme != nil else {
            throw HolidayExtrasAccountError.invalidResponse
        }
        return url
    }

    nonisolated static func normalized(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    nonisolated static func isValid(_ email: String) -> Bool {
        let email = normalized(email)
        guard email.count <= 254 else { return false }
        return email.range(
            of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#,
            options: .regularExpression
        ) != nil
    }

    private nonisolated static func generatedAccountPassword() -> String {
        "Countdown-\(UUID().uuidString)-\(UUID().uuidString)"
    }

    nonisolated static func tripInput(
        for event: CountdownEvent,
        calendar: Calendar = .current
    ) -> TravellerTripInput {
        let endDate = event.endDate ?? event.targetDate
        return TravellerTripInput(
            fromDate: travellerDate(event.targetDate, calendar: calendar),
            toDate: travellerDate(endDate, calendar: calendar),
            name: event.title,
            type: nil,
            outboundFlightReference: event.travelDetails?.flightReference,
            inboundFlightReference: event.travelDetails?.inboundFlightReference
        )
    }

    private nonisolated static func travellerDate(_ date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02dT00:00:00.000Z",
            components.year ?? 1970,
            components.month ?? 1,
            components.day ?? 1
        )
    }

    private func makeRequest<Variables: Encodable>(
        query: String,
        variables: Variables,
        bearerToken: String? = nil
    ) throws -> URLRequest {
        guard let endpoint, !apiKey.isEmpty else {
            throw HolidayExtrasAccountError.missingConfiguration
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(apiKey, forHTTPHeaderField: "X-Apikey")
        if let bearerToken {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(
            GraphQLRequest(query: query, variables: variables)
        )
        return request
    }

    private func perform<Response: Decodable>(
        _ request: URLRequest,
        operation: String
    ) async throws -> Response {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(request)
        } catch {
            await AuthDiagnostics.shared.record(
                operation: operation,
                statusCode: nil,
                responseData: nil,
                note: "transport=\(String(describing: error))"
            )
            throw HolidayExtrasAccountError.unavailable
        }

        guard let http = response as? HTTPURLResponse else {
            await AuthDiagnostics.shared.record(
                operation: operation,
                statusCode: nil,
                responseData: data,
                note: "response=non-http"
            )
            throw HolidayExtrasAccountError.invalidResponse
        }
        await AuthDiagnostics.shared.record(
            operation: operation,
            statusCode: http.statusCode,
            responseData: data
        )
        guard (200...299).contains(http.statusCode) else {
            Self.debugLog("Traveller HTTP \(http.statusCode)")
            throw HolidayExtrasAccountError.httpError(http.statusCode)
        }

        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            await AuthDiagnostics.shared.record(
                operation: "\(operation)-decode",
                statusCode: http.statusCode,
                responseData: data,
                note: String(describing: error)
            )
            Self.debugLog("Traveller response decoding failed: \(error)")
            throw HolidayExtrasAccountError.invalidResponse
        }
    }

    private func throwFirstGraphQLError(
        _ errors: [TravellerGraphQLError]?,
        operation: String = "request"
    ) throws {
        if let message = errors?.first?.message, !message.isEmpty {
            Self.logGraphQLErrors(errors ?? [], operation: operation)
            throw HolidayExtrasAccountError.rejected(message)
        }
    }

    private nonisolated static func isRetryableTripError(_ error: Error) -> Bool {
        guard let error = error as? HolidayExtrasAccountError else { return false }
        return switch error {
        case .invalidResponse, .unavailable, .tripCreationFailed:
            true
        case .httpError(let statusCode):
            statusCode >= 500
        default:
            false
        }
    }

    private nonisolated static func logGraphQLErrors(
        _ errors: [TravellerGraphQLError],
        operation: String
    ) {
        let metadata = errors.map {
            "code=\($0.extensions?.code ?? "none") field=\($0.extensions?.field ?? "none") service=\($0.extensions?.serviceName ?? "none")"
        }.joined(separator: ", ")
        debugLog("Traveller \(operation) GraphQL error: \(metadata)")
    }

    private nonisolated static func debugLog(_ message: String) {
#if DEBUG
        print("[CountdownAuth] \(message)")
#endif
    }

    private nonisolated static func bundleURL(for key: String) -> URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }
        return URL(string: value)
    }

    private nonisolated static func isExistingAccountError(_ error: TravellerGraphQLError) -> Bool {
        let code = error.extensions?.code?.uppercased() ?? ""
        if [
            "ACCOUNT_ALREADY_EXISTS",
            "CUSTOMER_ALREADY_EXISTS",
            "EMAIL_ALREADY_EXISTS",
            "USER_ALREADY_EXISTS"
        ].contains(code) {
            return true
        }

        let message = error.message.lowercased()
        if message.contains("already exists")
            || message.contains("already registered")
            || message.contains("account exists") {
            return true
        }

        return message == "failed to create user"
            && error.extensions?.field == "createCustomerAccount"
            && error.extensions?.serviceName == "auth"
    }

#if DEBUG
    private nonisolated static var isUITestMode: Bool {
        ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_HX_ACCOUNT"] == "1"
            || ProcessInfo.processInfo.arguments.contains("-countdown-ui-test-hx-account")
    }
#endif

    private static let accountHintsQuery = #"""
    query AccountHintsForEmailAddress($email: String!) {
      accountHintsForEmailAddress(email: $email) {
        hasAccount
        shouldPromptForLogin
        otpStatus {
          otpEnabled
          otpRequested
          otpLimitReached
        }
      }
    }
    """#

    private static let createAccountMutation = #"""
    mutation CreateCustomerAccount($email: EmailAddress!, $password: String!) {
      createCustomerAccount(userInput: { email: $email, password: $password }) {
        email
        id
        firebaseToken
      }
    }
    """#

    private static let generateOTPMutation = #"""
    mutation GenerateOTPCode($email: String!) {
      generateOTPCode(
        email: $email,
        language: "en",
        masterBrand: "HX",
        referrerUrl: "https://www.holidayextras.com",
        browser: "HEHA-iOS",
        operatingSystem: "iOS"
      ) {
        smsError
        emailError
        smsSentToContactNumberEnding
      }
    }
    """#

    private static let verifyOTPMutation = #"""
    mutation SignInCustomerWithOTP(
      $email: String!,
      $otp: String!,
      $language: String,
      $masterBrand: String,
      $referrerUrl: String,
      $browser: String,
      $operatingSystem: String
    ) {
      signInCustomerWithOTP(
        email: $email,
        otp: $otp,
        language: $language,
        masterBrand: $masterBrand,
        referrerUrl: $referrerUrl,
        browser: $browser,
        operatingSystem: $operatingSystem
      ) {
        success
        firebaseToken
      }
    }
    """#

    private static let passwordMutation = #"""
    mutation SignInCustomerWithEmailAndPassword(
      $email: String!,
      $password: String!,
      $language: String,
      $masterBrand: String,
      $referrerUrl: String,
      $browser: String,
      $operatingSystem: String
    ) {
      signInCustomerWithEmailAndPassword(
        email: $email,
        password: $password,
        language: $language,
        masterBrand: $masterBrand,
        referrerUrl: $referrerUrl,
        browser: $browser,
        operatingSystem: $operatingSystem
      ) {
        success
        firebaseToken
      }
    }
    """#

    private static let createTripMutation = #"""
    mutation CreateTrip($trip: TripInput!) {
      createTrip(trip: $trip) {
        ... on CreateTripSuccessResponse {
          trip {
            nextID: id(type: DO_IT_NEXT_TRIP_ID)
            rawID: id
            name
            from
            to
          }
        }
        ... on DuplicateResourceError { message existingId }
      }
    }
    """#

    private static let travellerIdentityQuery = #"""
    query GetTravellerIdentity {
      viewer: getTraveller {
        userExtId
      }
    }
    """#

    private static let mobileAppDeepLinkQuery = #"""
    query MobileAppDeepLink($tripID: String!, $launchID: String!) {
      mobileAppDeepLink(
        attribution: {
          launchId: $launchID
          campaign: "countdown_app"
        }
        behaviour: {
          navigateToTripWithId: $tripID
        }
      )
    }
    """#
}

enum HolidayExtrasAccountError: LocalizedError, Equatable, Sendable {
    case invalidEmail
    case missingConfiguration
    case unavailable
    case invalidResponse
    case httpError(Int)
    case rejected(String)
    case verificationUnavailable
    case invalidVerificationCode
    case invalidPassword
    case authenticationRequired
    case tripCreationFailed

    var errorDescription: String? {
        switch self {
        case .invalidEmail:
            "Enter a valid email address."
        case .missingConfiguration:
            "Holiday Extras isn’t configured in this build."
        case .unavailable:
            "We couldn’t reach Holiday Extras. Check your connection and try again."
        case .invalidResponse:
            "Holiday Extras returned an unexpected response. Please try again."
        case .httpError:
            "Holiday Extras is unavailable right now. Please try again."
        case .rejected:
            "Holiday Extras couldn’t complete that request. Please try again."
        case .verificationUnavailable:
            "We couldn’t send a code. Sign in with your Holiday Extras password instead."
        case .invalidVerificationCode:
            "That code isn’t right. Check it and try again."
        case .invalidPassword:
            "That password isn’t right. Check it and try again."
        case .authenticationRequired:
            "Sign in to Holiday Extras to save this trip."
        case .tripCreationFailed:
            "We couldn’t save this trip with Holiday Extras. Please try again."
        }
    }
}

struct TravellerTripInput: Encodable, Equatable, Sendable {
    let fromDate: String
    let toDate: String
    let name: String
    let type: String?
    let outboundFlightReference: String?
    let inboundFlightReference: String?
}

private struct GraphQLRequest<Variables: Encodable>: Encodable {
    let query: String
    let variables: Variables
}

private struct EmptyVariables: Encodable {}

private struct EmailVariables: Encodable {
    let email: String
}

private struct CreateAccountVariables: Encodable {
    let email: String
    let password: String
}

private struct OTPRequestVariables: Encodable {
    let email: String
}

private struct OTPVerificationVariables: Encodable {
    let email: String
    let otp: String
    let language: String
    let masterBrand: String
    let referrerUrl: String
    let browser: String
    let operatingSystem: String
}

private struct PasswordVariables: Encodable {
    let email: String
    let password: String
    let language: String
    let masterBrand: String
    let referrerUrl: String
    let browser: String
    let operatingSystem: String
}

private struct TripVariables: Encodable {
    let trip: TravellerTripInput
}

private struct MobileAppDeepLinkVariables: Encodable {
    let tripID: String
    let launchID: String
}

private struct AccountGraphQLResponse: Decodable {
    let data: DataPayload?
    let errors: [TravellerGraphQLError]?

    struct DataPayload: Decodable {
        let createCustomerAccount: CustomerAccount?
    }

    struct CustomerAccount: Decodable {
        let email: String?
        let firebaseToken: String?
    }
}

private struct AccountHintsGraphQLResponse: Decodable {
    let data: DataPayload?
    let errors: [TravellerGraphQLError]?

    struct DataPayload: Decodable {
        let accountHintsForEmailAddress: AccountHints?
    }

    struct AccountHints: Decodable {
        let hasAccount: Bool
        let otpStatus: OTPStatus?

        struct OTPStatus: Decodable {
            let otpRequested: Bool
        }
    }
}

private struct OTPGraphQLResponse: Decodable {
    let data: DataPayload?
    let errors: [TravellerGraphQLError]?

    struct DataPayload: Decodable {
        let generateOTPCode: OTPResult?
    }

    struct OTPResult: Decodable {
        let smsError: String?
        let emailError: String?
        let smsSentToContactNumberEnding: String?
    }
}

private struct SignInGraphQLResponse: Decodable {
    let data: DataPayload?
    let errors: [TravellerGraphQLError]?

    struct DataPayload: Decodable {
        let signInCustomerWithOTP: SignInResult?
        let signInCustomerWithEmailAndPassword: SignInResult?
    }

    struct SignInResult: Decodable {
        let success: Bool
        let firebaseToken: String?
    }
}

private struct TripGraphQLResponse: Decodable {
    let data: DataPayload?
    let errors: [TravellerGraphQLError]?

    struct DataPayload: Decodable {
        let createTrip: CreateTripResult?
    }

    struct CreateTripResult: Decodable {
        let existingId: String?
        let trip: Trip?
    }

    struct Trip: Decodable {
        let nextID: String?
        let rawID: String?
    }
}

private struct TravellerIdentityGraphQLResponse: Decodable {
    let data: DataPayload?
    let errors: [TravellerGraphQLError]?

    struct DataPayload: Decodable {
        let viewer: Viewer?
    }

    struct Viewer: Decodable {
        let userExtId: String
    }
}

private struct MobileAppDeepLinkGraphQLResponse: Decodable {
    let data: DataPayload?
    let errors: [TravellerGraphQLError]?

    struct DataPayload: Decodable {
        let mobileAppDeepLink: String?
    }
}

private struct TravellerGraphQLError: Decodable {
    let message: String
    let extensions: Extensions?

    struct Extensions: Decodable {
        let code: String?
        let field: String?
        let serviceName: String?
    }
}

actor AuthDiagnostics {
    static let shared = AuthDiagnostics()

    private struct Entry: Codable {
        let timestamp: String
        let operation: String
        let statusCode: Int?
        let response: String?
        let note: String?
    }

    private var entries: [Entry] = []

    func record(
        operation: String,
        statusCode: Int?,
        responseData: Data?,
        note: String? = nil
    ) {
#if DEBUG
        entries.append(
            Entry(
                timestamp: ISO8601DateFormatter().string(from: Date()),
                operation: operation,
                statusCode: statusCode,
                response: responseData.flatMap(Self.sanitizedResponse),
                note: note.map(Self.redactEmails)
            )
        )
        entries = Array(entries.suffix(40))

        guard let data = try? JSONEncoder().encode(entries),
              let directory = FileManager.default.urls(
                for: .documentDirectory,
                in: .userDomainMask
              ).first else { return }
        try? data.write(
            to: directory.appendingPathComponent("countdown-auth-diagnostics.json"),
            options: .atomic
        )
#endif
    }

    private nonisolated static func sanitizedResponse(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) else {
            return "<non-json response: \(data.count) bytes>"
        }
        let sanitized = sanitize(object)
        guard let sanitizedData = try? JSONSerialization.data(
            withJSONObject: sanitized,
            options: [.sortedKeys]
        ) else { return "<unreadable json>" }
        return String(data: sanitizedData, encoding: .utf8).map {
            String($0.prefix(8_000))
        }
    }

    private nonisolated static func sanitize(_ value: Any, key: String? = nil) -> Any {
        let sensitiveKeys: Set<String> = [
            "email", "password", "otp", "firebasetoken", "idtoken",
            "refreshtoken", "id", "existingid", "userextid",
            "smssenttocontactnumberending", "name", "from", "to"
        ]
        if let key, sensitiveKeys.contains(key.lowercased()) {
            if value is NSNull { return NSNull() }
            if let string = value as? String { return string.isEmpty ? "<empty>" : "<redacted-present>" }
            return "<redacted>"
        }
        if let dictionary = value as? [String: Any] {
            var result: [String: Any] = [:]
            for (childKey, child) in dictionary {
                result[childKey] = sanitize(child, key: childKey)
            }
            return result
        }
        if let array = value as? [Any] {
            return array.map { sanitize($0) }
        }
        if let string = value as? String {
            return redactEmails(string)
        }
        return value
    }

    private nonisolated static func redactEmails(_ value: String) -> String {
        value.replacingOccurrences(
            of: #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#,
            with: "<email>",
            options: [.regularExpression, .caseInsensitive]
        )
    }
}
