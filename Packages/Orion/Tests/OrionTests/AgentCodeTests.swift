@testable import Orion
import XCTest

final class AgentCodeTests: XCTestCase {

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
