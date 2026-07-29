//
//  HTTPClientError.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 20.03.2024.
//

import Foundation

public protocol HTTPClientUnreachableHostError {
    var isUnreachableHost: Bool { get }
}

public enum HTTPClientError<T: HTTPClientErrorResponse>: LocalizedError, HTTPClientUnreachableHostError {
    case server(response: T)
    case request(raw: Error)
    case encoding(raw: Error)
    case decoding(raw: Error, data: Data)
    case constructingURL
    case unreachableHost
    case notFound

    public var response: T? {
        if case .server(let response) = self {
            return response
        } else {
            return nil
        }
    }

    public var errorMessage: String? {
        switch self {
        case .server:
            "Server responded with an error"
        case .request:
            "Error performing a request"
        case .encoding:
            "Error encoding request body"
        case .decoding:
            "Error decoding response body"
        case .constructingURL:
            "Error constructing a request URL"
        case .unreachableHost:
            "Unable to perform request because the device is offline"
        case .notFound:
            "Resource not found"
        }
    }

    public var errorInfo: String? {
        switch self {
        case .server(let response):
            response.localizedDescription
        case .request(let raw), .encoding(let raw):
            raw.localizedDescription
        case .decoding(let raw, let data):
            """
            {
                error:\"\(raw.localizedDescription)\",
                raw:\"\(String(data: data, encoding: .utf8) ?? data.debugDescription)\"
            }
            """
        case .constructingURL, .unreachableHost, .notFound:
            nil
        }
    }

    public var isUnreachableHost: Bool {
        return if case .unreachableHost = self {
            true
        } else {
            false
        }
    }
}
