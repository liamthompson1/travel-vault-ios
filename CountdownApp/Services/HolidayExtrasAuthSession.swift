import Foundation
import Security

actor HolidayExtrasAuthSession {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let shared = HolidayExtrasAuthSession()

    private let apiKey: String
    private let transport: Transport
    private let persistsCredentials: Bool
    private var credential: StoredCredential?
    private var cachedIDToken: CachedIDToken?

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 25
        let session = URLSession(configuration: configuration)

        apiKey = Bundle.main.object(forInfoDictionaryKey: "FIREBASE_API_KEY") as? String ?? ""
        transport = { request in
            try await session.data(for: request)
        }
        persistsCredentials = true
        credential = Self.loadCredential()
    }

    init(
        apiKey: String,
        persistsCredentials: Bool = false,
        transport: @escaping Transport
    ) {
        self.apiKey = apiKey
        self.transport = transport
        self.persistsCredentials = persistsCredentials
        credential = persistsCredentials ? Self.loadCredential() : nil
    }

    func idToken(for email: String) async -> String? {
        let email = HolidayExtrasAccountService.normalized(email)

#if DEBUG
        if Self.isUITestMode, cachedIDToken?.email == email {
            return cachedIDToken?.value
        }
#endif

        if let cachedIDToken,
           cachedIDToken.email == email,
           cachedIDToken.expiresAt.timeIntervalSinceNow > 60 {
            return cachedIDToken.value
        }

        guard let credential, credential.email == email else { return nil }
        do {
            return try await refresh(using: credential)
        } catch {
            clearCredential()
            return nil
        }
    }

    func signIn(email: String, firebaseCustomToken: String) async throws -> String {
        let email = HolidayExtrasAccountService.normalized(email)
        guard !firebaseCustomToken.isEmpty else {
            throw HolidayExtrasAccountError.authenticationRequired
        }

#if DEBUG
        if Self.isUITestMode {
            let token = "ui-test-id-token"
            cachedIDToken = CachedIDToken(
                email: email,
                value: token,
                expiresAt: Date().addingTimeInterval(3_600)
            )
            return token
        }
#endif

        guard !apiKey.isEmpty else {
            throw HolidayExtrasAccountError.missingConfiguration
        }
        guard let url = URL(
            string: "https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=\(apiKey)"
        ) else {
            throw HolidayExtrasAccountError.missingConfiguration
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(
            CustomTokenRequest(token: firebaseCustomToken, returnSecureToken: true)
        )

        let response: CustomTokenResponse = try await perform(
            request,
            operation: "firebase-custom-token"
        )
        guard !response.idToken.isEmpty, !response.refreshToken.isEmpty else {
            throw HolidayExtrasAccountError.authenticationRequired
        }

        let newCredential = StoredCredential(email: email, refreshToken: response.refreshToken)
        setCredential(newCredential)
        cachedIDToken = CachedIDToken(
            email: email,
            value: response.idToken,
            expiresAt: Date().addingTimeInterval(response.expiryInterval)
        )
        return response.idToken
    }

    func userExternalID() -> String? {
        guard let storedUserExternalID = credential?.userExternalID else { return nil }
        let normalizedUserExternalID = storedUserExternalID
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return normalizedUserExternalID.isEmpty ? nil : normalizedUserExternalID
    }

    func storeUserExternalID(_ userExternalID: String, for email: String) {
        let email = HolidayExtrasAccountService.normalized(email)
        let userExternalID = userExternalID
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !userExternalID.isEmpty,
              let credential,
              credential.email == email else { return }
        setCredential(
            StoredCredential(
                email: credential.email,
                refreshToken: credential.refreshToken,
                userExternalID: userExternalID
            )
        )
    }

    private func refresh(using credential: StoredCredential) async throws -> String {
        guard !apiKey.isEmpty else {
            throw HolidayExtrasAccountError.missingConfiguration
        }
        guard let url = URL(string: "https://securetoken.googleapis.com/v1/token?key=\(apiKey)") else {
            throw HolidayExtrasAccountError.missingConfiguration
        }

        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "grant_type", value: "refresh_token"),
            URLQueryItem(name: "refresh_token", value: credential.refreshToken)
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue(
            "application/x-www-form-urlencoded",
            forHTTPHeaderField: "Content-Type"
        )
        request.httpBody = form.percentEncodedQuery?.data(using: .utf8)

        let response: RefreshTokenResponse = try await perform(
            request,
            operation: "firebase-refresh-token"
        )
        guard !response.idToken.isEmpty, !response.refreshToken.isEmpty else {
            throw HolidayExtrasAccountError.authenticationRequired
        }

        let refreshedCredential = StoredCredential(
            email: credential.email,
            refreshToken: response.refreshToken,
            userExternalID: credential.userExternalID
        )
        setCredential(refreshedCredential)
        cachedIDToken = CachedIDToken(
            email: credential.email,
            value: response.idToken,
            expiresAt: Date().addingTimeInterval(response.expiryInterval)
        )
        return response.idToken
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
#if DEBUG
            print("[CountdownAuth] Firebase HTTP \(http.statusCode)")
#endif
            throw HolidayExtrasAccountError.authenticationRequired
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
#if DEBUG
            print("[CountdownAuth] Firebase response decoding failed: \(error)")
#endif
            throw HolidayExtrasAccountError.invalidResponse
        }
    }

    private func setCredential(_ credential: StoredCredential) {
        self.credential = credential
        guard persistsCredentials else { return }
        Self.saveCredential(credential)
    }

    private func clearCredential() {
        credential = nil
        cachedIDToken = nil
        guard persistsCredentials else { return }
        Self.deleteCredential()
    }

    private nonisolated static var keychainService: String {
        "\(Bundle.main.bundleIdentifier ?? "com.holidayextras.countdown").holiday-extras-auth"
    }

    private nonisolated static let keychainAccount = "traveller-refresh-token"

    private nonisolated static func loadCredential() -> StoredCredential? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(StoredCredential.self, from: data)
    }

    private nonisolated static func saveCredential(_ credential: StoredCredential) {
        guard let data = try? JSONEncoder().encode(credential) else { return }
        deleteCredential()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    private nonisolated static func deleteCredential() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }

#if DEBUG
    private nonisolated static var isUITestMode: Bool {
        ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_HX_ACCOUNT"] == "1"
            || ProcessInfo.processInfo.arguments.contains("-countdown-ui-test-hx-account")
    }
#endif
}

private struct StoredCredential: Codable, Sendable {
    let email: String
    let refreshToken: String
    let userExternalID: String?

    init(
        email: String,
        refreshToken: String,
        userExternalID: String? = nil
    ) {
        self.email = email
        self.refreshToken = refreshToken
        self.userExternalID = userExternalID
    }
}

private struct CachedIDToken: Sendable {
    let email: String
    let value: String
    let expiresAt: Date
}

private struct CustomTokenRequest: Encodable {
    let token: String
    let returnSecureToken: Bool
}

private struct CustomTokenResponse: Decodable {
    let idToken: String
    let refreshToken: String
    let expiresIn: String

    var expiryInterval: TimeInterval {
        TimeInterval(expiresIn) ?? 3_600
    }
}

private struct RefreshTokenResponse: Decodable {
    let idToken: String
    let refreshToken: String
    let expiresIn: String

    private enum CodingKeys: String, CodingKey {
        case idToken = "id_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
    }

    var expiryInterval: TimeInterval {
        TimeInterval(expiresIn) ?? 3_600
    }
}
