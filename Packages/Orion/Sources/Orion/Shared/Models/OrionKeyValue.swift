//
//  OrionKeyValue.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 23.08.2023.
//

import Foundation

public struct OrionKeyValue: Codable, Equatable, Sendable {
    let key: String
    let value: String
}
