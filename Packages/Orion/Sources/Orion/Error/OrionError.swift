//
//  OrionError.swift
//  Orion
//
//  Created by Volodymyr Denysov on 23.10.24.
//

import Foundation

public enum OrionError: Error {
    case pageInfoNotProvided
    case apiRequest(raw: Error)
    case addingToCache(raw: Error)
}
