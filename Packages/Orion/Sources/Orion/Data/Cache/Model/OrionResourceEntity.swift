//
//  OrionResourceEntity.swift
//  Orion
//
//  Created by Volodymyr Denysov
//

import Foundation

struct OrionKeyValueEntity: Codable, Equatable, Sendable {
    let key: String
    let value: String
}

struct OrionResourceEntity: Codable, Equatable, Sendable {

    let `protocol`: String
    let domain: String
    let path: String
    let search: String
    let hash: String
    let params: [OrionKeyValueEntity]

    /// Creates an OrionResourceEntity from a legacy resource path string
    /// Used for migrating cached events that used the old string-based resource format
    /// See OrionEventPageInfoEntity
    static func from(path: String) -> OrionResourceEntity {
        OrionResourceEntity(
            protocol: "https",
            domain: "www.holidayextras.com",
            path: path,
            search: "",
            hash: "",
            params: []
        )
    }
}
