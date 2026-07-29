//
//  KeychainStorage.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 10.08.2023.
//

import Foundation

public final class KeychainStorage {

    private let service: String?
    private let logger: ConsoleLogger?

    public init(logger: ConsoleLogger? = nil) {
        service = Bundle.main.bundleIdentifier
        self.logger = logger
    }

    public init(service: String, logger: ConsoleLogger? = nil) {
        self.service = service
        self.logger = logger
    }

    public func set(_ value: String?, for key: String) throws {
        if let value {
            try set(value, for: key)
        } else {
            try removeValue(for: key)
        }
    }

    public func value(for key: String) throws -> String? {
        var query = query(for: key)
        query[kSecMatchLimit] = kSecMatchLimitOne
        query[kSecReturnAttributes] = kCFBooleanTrue
        query[kSecReturnData] = kCFBooleanTrue

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        switch status {
        case errSecSuccess:
            guard let item = result as? [String: Any],
                  let data = item[kSecValueData as String] as? Data,
                  let value = String(data: data, encoding: .utf8) else {
                logger?.error("Error decoding Keychain result into string")
                throw KeychainStorageError.dataDecoding()
            }
            return value
        case errSecItemNotFound:
            return nil
        default:
            logger?.error("Failed executing Keychain copy query with status: \(status) for key: \(key)")

            throw KeychainStorageError.failedQuery(
                .copy,
                forKey: key,
                withStatus: status
            )
        }
    }

    private func query(for key: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrSynchronizable: kCFBooleanFalse as Any,
            kSecAttrService: service as Any,
            kSecAttrAccount: key
        ]
    }

    private func set(_ value: String, for key: String) throws {
        guard let data = value.data(using: .utf8, allowLossyConversion: false) else {
            logger?.error("Error encoding data into a string")
            throw KeychainStorageError.dataEncoding()
        }

        var query = query(for: key)
        var status = SecItemCopyMatching(query as CFDictionary, nil)

        switch status {
        case errSecSuccess:
            let attributes = [kSecValueData: data]
            status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)

            if status != errSecSuccess {
                logger?.error(
                    "Failed executing Keychain update query with status: \(status) for key \(key), value: \(value)"
                )

                throw KeychainStorageError.failedQuery(
                    .update,
                    forKey: key,
                    value: value,
                    withStatus: status
                )
            }
        case errSecItemNotFound:
            query[kSecValueData] = data
            status = SecItemAdd(query as CFDictionary, nil)

            if status != errSecSuccess {
                logger?.error(
                    "Failed executing Keychain add query with status: \(status) for key \(key), value: \(value)"
                )

                throw KeychainStorageError.failedQuery(
                    .add,
                    forKey: key,
                    value: value,
                    withStatus: status
                )
            }
        default:
            logger?.error("Failed executing Keychain copy query with status: \(status) for key \(key), value: \(value)")

            throw KeychainStorageError.failedQuery(
                .copy,
                forKey: key,
                value: value,
                withStatus: status
            )
        }
    }

    private func removeValue(for key: String) throws {
        let query = query(for: key)
        let status = SecItemDelete(query as CFDictionary)

        switch status {
        case errSecSuccess, errSecItemNotFound:
            return
        default:
            logger?.error("Failed executing Keychain delete query with status: \(status) for key \(key)")

            throw KeychainStorageError.failedQuery(
                .delete,
                forKey: key,
                withStatus: status
            )
        }
    }
}
