//
//  KeychainStorageError.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 24.01.2024.
//

import Foundation

struct KeychainStorageError: LocalizedError {

    enum QueryType: String {
        case add
        case update
        case copy
        case delete
    }

    let message: String
    let info: String?

    var errorDescription: String? {
        message
    }

    private init(message: String, info: String? = nil) {
        self.message = message
        self.info = info
    }

    static func failedQuery(
        _ query: QueryType,
        forKey key: String,
        value: String? = nil,
        withStatus status: OSStatus
    ) -> KeychainStorageError {
        let message = if let value {
            "Error executing secure storage \(query.rawValue) query for key: \(key), value: \(value)"
        } else {
            "Error executing secure storage \(query.rawValue) query for key: \(key)"
        }

        return KeychainStorageError(message: message, info: status.description)
    }

    static func dataEncoding() -> KeychainStorageError {
        KeychainStorageError(message: "Failed to encode string value into data")
    }

    static func dataDecoding() -> KeychainStorageError {
        KeychainStorageError(message: "Failed to decode secure storage result data into a string")
    }
}
