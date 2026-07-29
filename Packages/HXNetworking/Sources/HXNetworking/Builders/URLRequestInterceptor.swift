//
//  URLRequestInterceptor.swift
//  HXNetworking
//
//  Created by Volodymyr Denysov on 6.11.24.
//

import Foundation

public protocol URLRequestInterceptor: Sendable {
    func adapt(_ request: URLRequest) async -> URLRequest
}
