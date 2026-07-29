//
//  ConsoleLogger.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 05.01.2024.
//

import Foundation
import OSLog

public final class ConsoleLogger: Sendable {

    private enum Level: String {
        case info = "INFO ℹ️"
        case debug = "DEBUG 🛠️"
        case warning = "WARNING ⚠️"
        case error = "ERROR 💥"
    }

    private let infoLogger: Logger
    private let debugLogger: Logger
    private let warningLogger: Logger
    private let errorLogger: Logger

    private let loggingFlags: ConsoleLoggingFlags

    public init(subsystem: String, loggingFlags: ConsoleLoggingFlags) {
        infoLogger = Logger(subsystem: subsystem, category: "info")
        debugLogger = Logger(subsystem: subsystem, category: "debug")
        warningLogger = Logger(subsystem: subsystem, category: "warning")
        errorLogger = Logger(subsystem: subsystem, category: "error")
        self.loggingFlags = loggingFlags
    }

    private func fileName(fromFilePath path: String) -> String {
        let fullFileName = path.components(separatedBy: "/").last
        return fullFileName?.components(separatedBy: ".").first ?? ""
    }

    private func isLoggingEnabled(for level: Level) -> Bool {
        switch level {
        case .info:
            return loggingFlags.shouldLogInfo
        case .debug:
            return loggingFlags.shouldDebugLog
        case .warning:
            return loggingFlags.shouldLogWarnings
        case .error:
            return loggingFlags.shouldLogErrors
        }
    }

    private func log(_ message: String, onLevel level: Level, file: String, function: String, line: Int) {
        let fileName = fileName(fromFilePath: file)
        let log = "[\(level.rawValue)] \(fileName)::\(function) [Line \(line)] \(message)"

        guard isLoggingEnabled(for: level) else {
            return
        }

        switch level {
        case .info:
            infoLogger.info("\(log)")
        case .debug:
            debugLogger.debug("\(log)")
        case .warning:
            warningLogger.warning("\(log)")
        case .error:
            errorLogger.error("\(log)")
        }
    }

    public func info(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        log(message, onLevel: .info, file: file, function: function, line: line)
    }

    public func debug(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        log(message, onLevel: .debug, file: file, function: function, line: line)
    }

    public func warning(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        log(message, onLevel: .warning, file: file, function: function, line: line)
    }

    public func error(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        log(message, onLevel: .error, file: file, function: function, line: line)
    }
}
