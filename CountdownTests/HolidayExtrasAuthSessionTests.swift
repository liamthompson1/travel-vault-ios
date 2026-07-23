import XCTest
@testable import Countdown

final class HolidayExtrasAuthSessionTests: XCTestCase {
    func testExchangesFirebaseCustomTokenForIDToken() async throws {
        let recorder = AuthRequestRecorder()
        let endpoint = URL(string: "https://identitytoolkit.googleapis.com")!
        let session = HolidayExtrasAuthSession(apiKey: "firebase-key") { request in
            recorder.set(request)
            let response = HTTPURLResponse(
                url: endpoint,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            let body = #"{"idToken":"firebase-id-token","refreshToken":"refresh-token","expiresIn":"3600"}"#
            return (Data(body.utf8), response)
        }

        let token = try await session.signIn(
            email: " Person@Example.com ",
            firebaseCustomToken: "firebase-custom-token"
        )

        XCTAssertEqual(token, "firebase-id-token")
        let cachedToken = await session.idToken(for: "person@example.com")
        XCTAssertEqual(cachedToken, "firebase-id-token")

        let request = try XCTUnwrap(recorder.value)
        XCTAssertEqual(request.url?.host, "identitytoolkit.googleapis.com")
        XCTAssertEqual(request.url?.path, "/v1/accounts:signInWithCustomToken")
        XCTAssertEqual(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "firebase-key")
        let json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any]
        )
        XCTAssertEqual(json["token"] as? String, "firebase-custom-token")
        XCTAssertEqual(json["returnSecureToken"] as? Bool, true)
    }
}

private final class AuthRequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var request: URLRequest?

    var value: URLRequest? {
        lock.withLock { request }
    }

    func set(_ request: URLRequest) {
        lock.withLock { self.request = request }
    }
}
