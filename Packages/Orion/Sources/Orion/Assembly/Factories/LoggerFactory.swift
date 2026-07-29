//
//  LoggerFactory.swift
//
//
//  Created by Volodymyr Denysov on 09.08.2024.
//

import HXFoundation

enum LoggerFactory {

    static func make(with loggingFlags: ConsoleLoggingFlags) -> ConsoleLogger {
        ConsoleLogger(subsystem: "com.holidayextras.orion", loggingFlags: loggingFlags)
    }
}
