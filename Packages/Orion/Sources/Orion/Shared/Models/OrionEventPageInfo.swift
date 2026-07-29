//
//  OrionEventPageInfo.swift
//  VoyagerAppSwift
//
//  Created by David Dobson on 12/07/2024.
//

import Foundation

public struct OrionEventPageInfo: Codable, Equatable, Sendable {

    public let id: String
    public let type: OrionEventPageType
    public let system: OrionEventPageSystem
    public let resource: OrionResource
    public let productType: OrionEventProductType?

    public init(
        type: OrionEventPageType,
        system: OrionEventPageSystem,
        resource: OrionResource,
        productType: OrionEventProductType? = nil
    ) {
        id = UUID.orionUUIDString()
        self.type = type
        self.system = system
        self.resource = resource
        self.productType = productType
    }
}
