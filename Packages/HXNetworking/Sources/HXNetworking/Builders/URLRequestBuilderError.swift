//
//  URLRequestBuilderError.swift
//  HXNetworking
//
//  Created by Volodymyr Denysov on 11.11.24.
//

import Foundation

public enum URLRequestBuilderError: LocalizedError {
    case constructingURL
    case encoding(raw: Swift.Error)

    public var errorDescription: String? {
        switch self {
        case .constructingURL:
            "Error constructing a request URL"
        case .encoding(let raw):
            "Error encoding request body: \(raw.localizedDescription)"
        }
    }
}
