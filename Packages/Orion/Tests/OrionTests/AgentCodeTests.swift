@testable import Orion
import XCTest

final class AgentCodeTests: XCTestCase {

    func test_CountdownAnalyticsIdentifiers_encodeAsExpected() throws {
        let metadata = OrionEventMetaEventBody(
            type: "load",
            service: "countdownapp",
            organisation: "Holiday Extras",
            environment: .production,
            schemaVersion: "v4.2.0",
            published: Date(timeIntervalSince1970: 0)
        )
        let metadataData = try JSONEncoder().encode(metadata)
        let metadataJSON = try XCTUnwrap(
            JSONSerialization.jsonObject(with: metadataData) as? [String: Any]
        )

        XCTAssertEqual(metadataJSON["service"] as? String, "countdownapp")

        let pageSystemData = try JSONEncoder().encode(
            OrionEventPageSystem.countdownApp
        )
        XCTAssertEqual(
            String(data: pageSystemData, encoding: .utf8),
            "\"countdownapp\""
        )

        let customerStateEncoder = JSONEncoder()
        XCTAssertEqual(
            String(
                data: try customerStateEncoder.encode(
                    OrionCustomerState.recognisedWithEmail
                ),
                encoding: .utf8
            ),
            "\"recognised_with_email\""
        )
        XCTAssertEqual(
            String(
                data: try customerStateEncoder.encode(
                    OrionCustomerState.recognisedWithAccount
                ),
                encoding: .utf8
            ),
            "\"recognised_with_account\""
        )
    }

    func test_AgentCode_validStrings_agentCodeIsCreated() {
        let validAgentCodes = [
            "ABC", // 3 char
            "ABCD", // 4 char
            "ABCDE", // 5 char
            "12345", // All numbers
            "ABC12", // Letters and numbers
            "123AB", // Numbers and letters
            "A2C4E" // Random mix
        ]

        for agentCodeToTest in validAgentCodes {
            let result = AgentCode(rawValue: agentCodeToTest)
            XCTAssertNotNil(result)
        }
    }

    func test_AgentCode_inValidStrings_agentCodeIsNotCreated() {
        let invalidAgentCodes = [
            "A", // 1 char
            "AB", // 2 char
            "123456", // 6+ char
            "ABC£1", // invalid character
            "!@£$%" // invalid characters
        ]

        for agentCodeToTest in invalidAgentCodes {
            let result = AgentCode(rawValue: agentCodeToTest)
            XCTAssertNil(result)
        }
    }

    func test_defaultAuth_isEqualTo_MBDS1() {
        XCTAssertEqual(AgentCode.defaultAuth.rawValue, "MBDS1")
    }

    func test_defaultUnauth_isEqualTo_MBAP1() {
        XCTAssertEqual(AgentCode.defaultUnauth.rawValue, "MBAP1")
    }
}
