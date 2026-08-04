import XCTest
@testable import Countdown

final class HolidayExtrasAccountServiceTests: XCTestCase {
    private let endpoint = URL(string: "https://example.test/graphql")!

    func testCreatesAccountFromSuccessfulResponse() async throws {
        let recorder = RequestRecorder()
        let service = HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { [endpoint] request in
            recorder.append(request)
            let query = try Self.query(from: request)
            let body = query.contains("AccountHintsForEmailAddress")
                ? #"{"data":{"accountHintsForEmailAddress":{"hasAccount":false}}}"#
                : #"{"data":{"createCustomerAccount":{"email":"person@example.com","id":123,"firebaseToken":"custom-token"}}}"#
            return (Data(body.utf8), Self.httpResponse(url: endpoint))
        }

        let result = try await service.createOrConnect(email: " Person@Example.com ")

        XCTAssertEqual(result, .created(firebaseCustomToken: "custom-token"))
        XCTAssertEqual(recorder.values.count, 2)
    }

    func testRecognisesAnExistingAccount() async throws {
        let recorder = RequestRecorder()
        let service = HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { [endpoint] request in
            recorder.append(request)
            let body = #"{"data":{"accountHintsForEmailAddress":{"hasAccount":true,"shouldPromptForLogin":true,"otpStatus":{"otpEnabled":true,"otpRequested":false,"otpLimitReached":false}}}}"#
            return (Data(body.utf8), Self.httpResponse(url: endpoint))
        }

        let result = try await service.createOrConnect(email: "person@example.com")

        XCTAssertEqual(result, .existing(otpAlreadyRequested: false))
        XCTAssertEqual(recorder.values.count, 1)
    }

    func testExistingAccountUsesCodeAlreadyRequestedByAccountHints() async throws {
        let service = makeService(
            response: #"{"data":{"accountHintsForEmailAddress":{"hasAccount":true,"otpStatus":{"otpRequested":true}}}}"#
        )

        let result = try await service.createOrConnect(email: "person@example.com")

        XCTAssertEqual(result, .existing(otpAlreadyRequested: true))
    }

    func testNewAccountFallsBackToPasswordSignInWhenCreateResponseHasNoToken() async throws {
        let recorder = RequestRecorder()
        let service = HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { [endpoint] request in
            recorder.append(request)
            let query = try Self.query(from: request)
            let body: String
            if query.contains("AccountHintsForEmailAddress") {
                body = #"{"data":{"accountHintsForEmailAddress":{"hasAccount":false}}}"#
            } else if query.contains("CreateCustomerAccount") {
                body = #"{"data":{"createCustomerAccount":{"email":"person@example.com","id":"123","firebaseToken":null}}}"#
            } else {
                body = #"{"data":{"signInCustomerWithEmailAndPassword":{"success":true,"firebaseToken":"password-custom-token"}}}"#
            }
            return (Data(body.utf8), Self.httpResponse(url: endpoint))
        }

        let result = try await service.createOrConnect(email: "person@example.com")

        XCTAssertEqual(result, .created(firebaseCustomToken: "password-custom-token"))
        XCTAssertEqual(recorder.values.count, 3)

        let createJSON = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: recorder.values[1].httpBody ?? Data()) as? [String: Any]
        )
        let signInJSON = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: recorder.values[2].httpBody ?? Data()) as? [String: Any]
        )
        let createVariables = try XCTUnwrap(createJSON["variables"] as? [String: Any])
        let signInVariables = try XCTUnwrap(signInJSON["variables"] as? [String: Any])
        let generatedPassword = try XCTUnwrap(createVariables["password"] as? String)
        XCTAssertFalse(generatedPassword.isEmpty)
        XCTAssertEqual(signInVariables["password"] as? String, generatedPassword)
    }

    func testRejectsInvalidEmailBeforeMakingRequest() async {
        let service = HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { _ in
            XCTFail("Invalid email should not make a network request")
            throw URLError(.badURL)
        }

        do {
            _ = try await service.createOrConnect(email: "not-an-email")
            XCTFail("Expected invalid email to throw")
        } catch let error as HolidayExtrasAccountError {
            XCTAssertEqual(error, .invalidEmail)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testMapsTransportFailureToUsefulError() async {
        let service = HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { _ in
            throw URLError(.notConnectedToInternet)
        }

        do {
            _ = try await service.createOrConnect(email: "person@example.com")
            XCTFail("Expected network failure to throw")
        } catch let error as HolidayExtrasAccountError {
            XCTAssertEqual(error, .unavailable)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testRequestsAndVerifiesOTPForExistingAccount() async throws {
        let recorder = RequestRecorder()
        let service = HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { [endpoint] request in
            recorder.append(request)
            let query = try XCTUnwrap(
                (try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any])?["query"] as? String
            )
            let body: String
            if query.contains("GenerateOTPCode") {
                body = #"{"data":{"generateOTPCode":{"smsError":null,"emailError":null,"smsSentToContactNumberEnding":"42"}}}"#
            } else {
                body = #"{"data":{"signInCustomerWithOTP":{"success":true,"firebaseToken":"existing-custom-token"}}}"#
            }
            return (Data(body.utf8), Self.httpResponse(url: endpoint))
        }

        let phoneEnding = try await service.requestOTP(email: " Person@Example.com ")
        let token = try await service.verifyOTP(email: "person@example.com", code: "123456")

        XCTAssertEqual(phoneEnding, "42")
        XCTAssertEqual(token, "existing-custom-token")
        XCTAssertEqual(recorder.values.count, 2)

        let verificationJSON = try XCTUnwrap(
            try JSONSerialization.jsonObject(
                with: recorder.values[1].httpBody ?? Data()
            ) as? [String: Any]
        )
        let verificationQuery = try XCTUnwrap(verificationJSON["query"] as? String)
        let verificationVariables = try XCTUnwrap(verificationJSON["variables"] as? [String: Any])
        XCTAssertTrue(verificationQuery.contains("masterBrand: $masterBrand"))
        XCTAssertEqual(verificationVariables["masterBrand"] as? String, "HX")
        XCTAssertEqual(verificationVariables["browser"] as? String, "HEHA-iOS")
        XCTAssertEqual(verificationVariables["operatingSystem"] as? String, "iOS")
    }

    func testOTPGraphQLErrorIsReportedAsAnInvalidCode() async {
        let service = makeService(
            response: #"{"errors":[{"message":"OTP validation failed","extensions":{"field":"signInCustomerWithOTP","code":"UNAUTHENTICATED","serviceName":"auth"}}]}"#
        )

        do {
            _ = try await service.verifyOTP(email: "person@example.com", code: "123456")
            XCTFail("Expected OTP verification to fail")
        } catch let error as HolidayExtrasAccountError {
            XCTAssertEqual(error, .invalidVerificationCode)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCreatesTravellerTripWithDatesNameAndFlightReference() async throws {
        let recorder = RequestRecorder()
        let service = HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { [endpoint] request in
            recorder.append(request)
            let body = #"{"data":{"createTrip":{"trip":{"nextID":"trip-123","rawID":"raw-trip-123"}}}}"#
            return (Data(body.utf8), Self.httpResponse(url: endpoint))
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 8, day: 12)))
        let end = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 8, day: 19)))
        let event = CountdownEvent(
            title: "Mallorca holiday",
            targetDate: start,
            endDate: end,
            category: .holiday,
            travelDetails: TravelDetails(
                departureAirport: "LHR",
                arrivalAirport: "PMI",
                airline: "British Airways",
                flightNumber: "BA1234",
                finalDestination: "Palma",
                flightReference: "flight-ref-123",
                returnAirline: "British Airways",
                returnFlightNumber: "BA4321",
                inboundFlightReference: "flight-ref-456"
            )
        )

        let tripID = try await service.createTrip(for: event, idToken: "firebase-id-token")

        XCTAssertEqual(tripID, "trip-123")
        let request = try XCTUnwrap(recorder.values.last)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer firebase-id-token")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Apikey"), "test-key")

        let json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any]
        )
        let variables = try XCTUnwrap(json["variables"] as? [String: Any])
        let trip = try XCTUnwrap(variables["trip"] as? [String: Any])
        XCTAssertEqual(trip["fromDate"] as? String, "2027-08-12T00:00:00.000Z")
        XCTAssertEqual(trip["toDate"] as? String, "2027-08-19T00:00:00.000Z")
        XCTAssertEqual(trip["name"] as? String, "Mallorca holiday")
        XCTAssertNil(trip["type"])
        XCTAssertEqual(trip["outboundFlightReference"] as? String, "flight-ref-123")
        XCTAssertEqual(trip["inboundFlightReference"] as? String, "flight-ref-456")

        let query = try XCTUnwrap(json["query"] as? String)
        XCTAssertTrue(query.contains("nextID: id(type: DO_IT_NEXT_TRIP_ID)"))
        XCTAssertTrue(query.contains("rawID: id"))
    }

    func testCreatedTripFallsBackToRawIDWhileTypedIDPropagates() async throws {
        let service = makeService(
            response: #"{"data":{"createTrip":{"trip":{"nextID":null,"rawID":"raw-trip-123"}}}}"#
        )

        let tripID = try await service.createTrip(
            for: CountdownEvent(title: "Trip", targetDate: .now, category: .holiday),
            idToken: "id-token"
        )

        XCTAssertEqual(tripID, "raw-trip-123")
    }

    func testCreatedTripRetriesWhileNewAccountPropagates() async throws {
        let recorder = RequestRecorder()
        let service = HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { [endpoint] request in
            recorder.append(request)
            let body = recorder.values.count == 1
                ? #"{"data":{"createTrip":null}}"#
                : #"{"data":{"createTrip":{"trip":{"nextID":null,"rawID":"raw-trip-after-retry"}}}}"#
            return (Data(body.utf8), Self.httpResponse(url: endpoint))
        }

        let tripID = try await service.createTrip(
            for: CountdownEvent(title: "Trip", targetDate: .now, category: .holiday),
            idToken: "id-token"
        )

        XCTAssertEqual(tripID, "raw-trip-after-retry")
        XCTAssertEqual(recorder.values.count, 2)
    }

    func testTripWithoutReturnDateUsesDepartureDayForRequiredEndDate() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 3, day: 4)))
        let event = CountdownEvent(title: "Open trip", targetDate: start, category: .holiday)

        let input = HolidayExtrasAccountService.tripInput(for: event, calendar: calendar)

        XCTAssertEqual(input.fromDate, "2027-03-04T00:00:00.000Z")
        XCTAssertEqual(input.toDate, input.fromDate)
    }

    func testDuplicateTripReturnsExistingID() async throws {
        let service = makeService(
            response: #"{"data":{"createTrip":{"message":"Already exists","existingId":"existing-trip"}}}"#
        )

        let tripID = try await service.createTrip(
            for: CountdownEvent(title: "Trip", targetDate: .now, category: .holiday),
            idToken: "id-token"
        )

        XCTAssertEqual(tripID, "existing-trip")
    }

    func testCreatesAuthenticatedMobileAppLinkForExactTrip() async throws {
        let recorder = RequestRecorder()
        let service = HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { [endpoint] request in
            recorder.append(request)
            let body = #"{"data":{"mobileAppDeepLink":"https://app.holidayextras.com/open-trip"}}"#
            return (Data(body.utf8), Self.httpResponse(url: endpoint))
        }

        let url = try await service.mobileAppDeepLink(
            forTripID: "trip-123",
            idToken: "firebase-id-token"
        )

        XCTAssertEqual(url.absoluteString, "https://app.holidayextras.com/open-trip")
        let request = try XCTUnwrap(recorder.values.last)
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Authorization"),
            "Bearer firebase-id-token"
        )

        let json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: request.httpBody ?? Data())
                as? [String: Any]
        )
        let variables = try XCTUnwrap(json["variables"] as? [String: Any])
        XCTAssertEqual(variables["tripID"] as? String, "trip-123")
        XCTAssertFalse((variables["launchID"] as? String ?? "").isEmpty)

        let query = try XCTUnwrap(json["query"] as? String)
        XCTAssertTrue(query.contains("navigateToTripWithId: $tripID"))
        XCTAssertTrue(query.contains(#"campaign: "countdown_app""#))
    }

    func testGetsTravellerUserExternalIDForOrionIdentity() async throws {
        let recorder = RequestRecorder()
        let service = HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { [endpoint] request in
            recorder.append(request)
            let body = #"{"data":{"viewer":{"userExtId":"hx-user-ext-123"}}}"#
            return (Data(body.utf8), Self.httpResponse(url: endpoint))
        }

        let userExternalID = try await service.userExternalID(
            idToken: "firebase-id-token"
        )

        XCTAssertEqual(userExternalID, "hx-user-ext-123")
        let request = try XCTUnwrap(recorder.values.last)
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Authorization"),
            "Bearer firebase-id-token"
        )
        let query = try Self.query(from: request)
        XCTAssertTrue(query.contains("viewer: getTraveller"))
        XCTAssertTrue(query.contains("userExtId"))
    }

    private func makeService(response body: String) -> HolidayExtrasAccountService {
        HolidayExtrasAccountService(
            endpoint: endpoint,
            apiKey: "test-key"
        ) { [endpoint] _ in
            return (Data(body.utf8), Self.httpResponse(url: endpoint))
        }
    }

    private static func httpResponse(url: URL) -> HTTPURLResponse {
        HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
    }

    private static func query(from request: URLRequest) throws -> String {
        let json = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any]
        )
        return try XCTUnwrap(json["query"] as? String)
    }
}

private final class RequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []

    var values: [URLRequest] {
        lock.withLock { requests }
    }

    func append(_ request: URLRequest) {
        lock.withLock { requests.append(request) }
    }
}
