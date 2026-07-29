//
//  OrionAPI.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 02.08.2023.
//

import Foundation
import HXNetworking

protocol OrionAPI: Sendable {
    func submitEvent(_ event: OrionAnalyticsEvent, isCache: Bool) async throws -> OrionSubmitEventResponse
}

final class OrionAPIImpl: OrionAPI {

    private let httpClient: HTTPClient<OrionSubmitEventResponse>
    private let mapper: OrionAPIMapper

    init(httpClient: HTTPClient<OrionSubmitEventResponse>, apiMapper: OrionAPIMapper) {
        self.httpClient = httpClient
        mapper = apiMapper
    }

    func submitEvent(_ event: OrionAnalyticsEvent, isCache: Bool) async throws -> OrionSubmitEventResponse {
        let body = mapper.toBody(event, isCache: isCache)
        return try await httpClient.performRequest(method: .post, body: body)
    }
}
