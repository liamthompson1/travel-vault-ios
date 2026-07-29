//
//  OrionEventActionObject.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 14.08.2023.
//

import Foundation

public struct OrionEventActionObject: Codable, Sendable {

    private enum CodingKeys: CodingKey {
        case id
        case name
        case type
        case text
        case location
        case href
        case value
    }

    let id: String?
    let name: String
    let type: String?
    let text: String?
    let location: String?
    let href: String?
    let value: String?

    public init(
        id: String? = nil,
        name: String,
        type: String? = nil,
        text: String? = nil,
        location: String? = nil,
        href: String? = nil,
        value: String? = nil
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.text = text
        self.location = location
        self.href = href
        self.value = value
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(type, forKey: .type)
        try container.encode(text, forKey: .text)
        try container.encode(location, forKey: .location)
        try container.encode(href, forKey: .href)
        try container.encode(value, forKey: .value)
    }
}
