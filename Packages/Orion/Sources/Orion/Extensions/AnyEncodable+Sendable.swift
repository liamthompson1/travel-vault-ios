//
//  AnyEncodable+Sendable.swift
//  Orion
//
//  Created by Volodymyr Denysov on 14.04.25.
//

import AnyCodable
import Foundation

extension AnyEncodable: @unchecked @retroactive Sendable {}
