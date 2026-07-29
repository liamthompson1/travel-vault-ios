//
//  OrionEventPageInfoEntity.swift
//  Orion
//
//  Created by Volodymyr Denysov
//

import Foundation

/// The resource used to be of type String stored under key resourcePath.
/// It has been migrated to OrionResourceEntity under key resource.
/// The custom decoding handles the old format.
struct OrionEventPageInfoEntity: Codable, Equatable, Sendable {

    private enum CodingKeys: String, CodingKey {
        case id
        case type
        case system
        case resource
        case productType
        case resourcePath // Legacy key for migration
    }

    let id: String
    let type: OrionEventPageType
    let system: OrionEventPageSystem
    let resource: OrionResourceEntity
    let productType: OrionEventProductType?

    // swiftlint:disable line_length

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        type = try container.decode(OrionEventPageType.self, forKey: .type)
        system = try container.decode(OrionEventPageSystem.self, forKey: .system)

        if let resourceEntity = try? container.decode(OrionResourceEntity.self, forKey: .resource) {
            resource = resourceEntity
        } else if let resourcePathString = try? container.decode(String.self, forKey: .resourcePath) {
            resource = OrionResourceEntity.from(path: resourcePathString)
        } else {
            let message = "Resource not found neither for key 'resource' of type 'OrionResourceEntity', nor for key 'resourcePath' of type String"
            let context = DecodingError.Context(codingPath: [CodingKeys.resource], debugDescription: message)
            throw DecodingError.typeMismatch(OrionResourceEntity.self, context)
        }

        productType = try container.decodeIfPresent(OrionEventProductType.self, forKey: .productType)
    }

    // swiftlint:enable line_length

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
        try container.encode(system, forKey: .system)
        try container.encode(resource, forKey: .resource)
        try container.encodeIfPresent(productType, forKey: .productType)
    }
}
