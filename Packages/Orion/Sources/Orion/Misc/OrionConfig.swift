//
//  OrionConfig.swift
//  Orion
//
//  Created by Volodymyr Denysov on 21.04.25.
//

import HXFoundation

public struct OrionConfig {

    public let environment: OrionEnvironment
    public let appGroup: String
    public let loggingFlags: ConsoleLoggingFlags
    public let initialSessionId: String?
    public let serviceName: String

    public init(
        environment: OrionEnvironment,
        appGroup: String,
        loggingFlags: ConsoleLoggingFlags,
        initialSessionId: String? = nil,
        serviceName: String = "hxmobileapp"
    ) {
        self.environment = environment
        self.appGroup = appGroup
        self.loggingFlags = loggingFlags
        self.initialSessionId = initialSessionId
        self.serviceName = serviceName
    }
}
