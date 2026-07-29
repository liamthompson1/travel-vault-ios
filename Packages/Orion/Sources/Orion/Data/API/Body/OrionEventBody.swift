//
//  OrionEventBody.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 02.08.2023.
//

import AnyCodable
import Foundation

private struct DynamicCodingKey: CodingKey {

    let stringValue: String
    let intValue: Int? = nil

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        nil
    }
}

struct OrionEventBody: Encodable, Sendable {

    private enum CodingKeys: String, CodingKey {
        case meta
        case tracking
        case user
    }

    let meta: OrionEventMetaBody
    let tracking: OrionEventTrackingBody
    let user: OrionEventUserBody
    let metadata: [String: AnyEncodable]

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(meta, forKey: .meta)
        try container.encode(tracking, forKey: .tracking)
        try container.encode(user, forKey: .user)

        for (key, value) in metadata {
            if let codingKey = DynamicCodingKey(stringValue: key) {
                var entryContainer = encoder.container(keyedBy: DynamicCodingKey.self)
                try entryContainer.encode(value, forKey: codingKey)
            }
        }
    }
}
