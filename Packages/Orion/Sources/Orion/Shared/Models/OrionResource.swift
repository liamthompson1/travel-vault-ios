//
//  OrionResource.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 23.08.2023.
//

import Foundation

public struct OrionResource: Codable, Equatable, Sendable {

    let `protocol`: String
    let domain: String
    let path: String
    let search: String
    let hash: String
    let params: [OrionKeyValue]

    public init(
        protocol: String,
        domain: String,
        path: String,
        search: String,
        hash: String,
        params: [OrionKeyValue]
    ) {
        self.protocol = `protocol`
        self.domain = domain
        self.path = path
        self.search = search
        self.hash = hash
        self.params = params
    }
}
