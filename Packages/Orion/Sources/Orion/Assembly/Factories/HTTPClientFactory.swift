//
//  HTTPClientFactory.swift
//
//
//  Created by Volodymyr Denysov on 07.08.2024.
//

import Foundation
import HXNetworking

enum HTTPClientFactory {

    private static func baseURL(for environment: OrionEnvironment) -> URL {
        switch environment {
        case .production:
            URL(string: "https://collector.holidayextras.co.uk/collect")!
        case .staging, .test, .development:
            URL(string: "https://orion-staging.dock-yard.io/collect")!
        }
    }

    static func create(for environment: OrionEnvironment) -> HTTPClient<OrionSubmitEventResponse> {
        let baseURL = baseURL(for: environment)

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZZZZZ"

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .formatted(dateFormatter)
        encoder.keyEncodingStrategy = .convertToSnakeCase

        return HTTPClient(baseURL: baseURL, encoder: encoder, responseParser: DefaultResponseParser())
    }
}
