//
//  OrionEventProductType.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 09.08.2023.
//

import Foundation

// https://github.com/holidayextras/data-platform-message-schemas/blob/staging/schemas/common/product_type/v1.4.3/schema.json

public struct OrionEventProductType: RawRepresentable, Sendable, Equatable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let hotel = OrionEventProductType(rawValue: "hotel")
    public static let spa = OrionEventProductType(rawValue: "spa")
}

extension OrionEventProductType: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        rawValue = try container.decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
