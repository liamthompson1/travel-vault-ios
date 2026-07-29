//
//  OrionErrorEvent.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 23.08.2023.
//

import Foundation

public enum OrionErrorEventSource: String, Codable, Sendable {
    case client
    case server
}

public struct OrionErrorEvent: Codable, Sendable {

    let message: String
    let source: OrionErrorEventSource
    let exception: Bool?
    let supplier: String?
    let code: String
    let info: String?

    public init(
        message: String,
        source: OrionErrorEventSource = .client,
        exception: Bool?,
        supplier: String? = nil,
        code: String,
        info: String? = nil
    ) {
        self.message = message
        self.source = source
        self.exception = exception
        self.supplier = supplier
        self.code = code
        self.info = info
    }
}
