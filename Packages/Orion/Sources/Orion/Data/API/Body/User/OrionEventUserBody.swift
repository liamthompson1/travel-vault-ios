//
//  OrionEventUserBody.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 04.08.2023.
//

import Foundation

struct OrionEventUserBody: Encodable {

    private enum CodingKeys: String, CodingKey {
        case userExternalId = "user_ext_id"
        case tags
    }

    let userExternalId: String?
    let tags: [OrionEventTagBody]

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(userExternalId, forKey: .userExternalId)
        try container.encode(tags, forKey: .tags)
    }
}
