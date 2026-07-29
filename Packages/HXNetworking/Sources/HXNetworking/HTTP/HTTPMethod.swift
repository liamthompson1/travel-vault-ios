//
//  HTTPMethod.swift
//  HXNetworking
//
//  Created by Volodymyr Denysov on 6.11.24.
//

import Foundation

public enum HTTPMethod: String, Sendable {
    case post = "POST"
    case get = "GET"
    case put = "PUT"
    case delete = "DELETE"
}
