//
//  URLError.Code+IsUnreachable.swift
//  HXNetworking
//
//  Created by Volodymyr Denysov on 30.07.25.
//

import Foundation

public extension URLError.Code {

    var isUnreachable: Bool {
        return switch self {
        case .notConnectedToInternet,
             .cannotConnectToHost,
             .networkConnectionLost,
             .timedOut:
            true
        default:
            false
        }
    }
}
