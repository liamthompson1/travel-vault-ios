//
//  ResponseParserResult.swift
//  HXNetworking
//
//  Created by Daniel Petrov on 15.09.25.
//

import Foundation

public enum ResponseParserResult {
    case success
    case error
    case notFound
}

public protocol ResponseParser: Sendable {
    func parse(httpUrlResponse: HTTPURLResponse?) -> ResponseParserResult
}

public struct DefaultResponseParser: ResponseParser {

    public init() {}
    public func parse(httpUrlResponse: HTTPURLResponse?) -> ResponseParserResult {
        let isSuccess = httpUrlResponse?.statusCode == 200

        return isSuccess ? .success : .error
    }
}
