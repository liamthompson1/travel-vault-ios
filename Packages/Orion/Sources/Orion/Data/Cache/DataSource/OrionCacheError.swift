//
//  OrionCacheError.swift
//  Orion
//
//  Created by Volodymyr Denysov on 14.04.25.
//

import Foundation

enum OrionCacheError: Error {
    case adding(raw: Error)
    case fetching(raw: Error)
    case deleting(raw: Error)
    case pageInfoEncoding(raw: Error)
    case metadataDecoding(raw: Error)
    case pageInfoDecoding(raw: Error)
}
