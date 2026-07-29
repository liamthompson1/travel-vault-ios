//
//  AgentCode.swift
//  VoyagerAppSwift
//
//  Created by Adam Cocking on 18/03/2024.
//

import Foundation

public struct AgentCode: Sendable {

    /// Regex obtained from v1.0.1 of the schema
    /// https://schema-registry.dock-yard.io/browse/common/agent_code/v1.0.1/schema.json
    private static let agentCodeRegEx = "^[A-Z0-9]{3,5}$"

    private static func isValidAgentCode(_ input: String) -> Bool {
        input.range(of: agentCodeRegEx, options: .regularExpression) != nil
    }

    public static let defaultAuth = AgentCode(defaultValue: "MBDS1")
    public static let defaultUnauth = AgentCode(defaultValue: "MBAP1")

    public let rawValue: String

    private init(defaultValue: String) {
        rawValue = defaultValue
    }

    public init?(rawValue: String) {
        guard Self.isValidAgentCode(rawValue) else {
            return nil
        }

        self.rawValue = rawValue
    }
}
