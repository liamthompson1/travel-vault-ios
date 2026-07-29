//
//  ConsoleLoggingFlags.swift
//  HXFoundation
//
//  Created by Stefan Andreev on 18.12.24.
//

import Foundation

public struct ConsoleLoggingFlags: Sendable {
    let shouldLogErrors: Bool
    let shouldLogInfo: Bool
    let shouldLogWarnings: Bool
    let shouldDebugLog: Bool

    public init(shouldLogErrors: Bool, shouldLogInfo: Bool, shouldLogWarnings: Bool, shouldDebugLog: Bool) {
        self.shouldLogErrors = shouldLogErrors
        self.shouldLogInfo = shouldLogInfo
        self.shouldLogWarnings = shouldLogWarnings
        self.shouldDebugLog = shouldDebugLog
    }
}
