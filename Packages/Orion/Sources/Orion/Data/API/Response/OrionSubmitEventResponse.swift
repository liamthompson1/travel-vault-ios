//
//  OrionSubmitEventResponse.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 04.08.2023.
//

import Foundation
import HXNetworking

enum OrionSubmitEventStatusResponse: String, Decodable {
    case valid
    case invalid
    case error
}

struct OrionValidationErrorResponse: Decodable {
    let instancePath: String?
    let schemaPath: String?
    let keyword: String?
    let params: [String: String]?
    let message: String?
}

struct OrionErrorDetailsResponse: Decodable {
    let type: String
    let validationErrors: [OrionValidationErrorResponse]?
    let schemaName: String?
    let parsingError: String?
}

struct OrionSubmitEventResponse: HTTPClientErrorResponse {
    let status: OrionSubmitEventStatusResponse
    let collectionId: String
    let details: OrionErrorDetailsResponse?
}
