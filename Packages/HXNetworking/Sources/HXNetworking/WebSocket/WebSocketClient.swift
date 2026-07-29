//
//  WebSocketClient.swift
//  HXNetworking
//
//  Created by Volodymyr Denysov on 30.10.24.
//

import Foundation

public final class WebSocketClient: Sendable {

    private let session = URLSession(configuration: .default)
    private let baseURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private let defaultHeaders: [String: String]
    private let interceptors: [URLRequestInterceptor]

    public init(
        baseURL: URL,
        defaultHeaders: [String: String] = [:],
        encoder: JSONEncoder = JSONEncoder(),
        decoder: JSONDecoder = JSONDecoder(),
        interceptors: [URLRequestInterceptor] = []
    ) {
        self.baseURL = baseURL
        self.encoder = encoder
        self.decoder = decoder

        self.defaultHeaders = defaultHeaders
        self.interceptors = interceptors
    }

    public func task<InMessage: Decodable, OutMessage: Encodable>(
        _ urlPath: String? = nil,
        headers: [String: String] = [:],
        queryItems: [URLQueryItem] = []
    ) async throws -> WebSocketTask<InMessage, OutMessage> {
        let requestBuilder = URLRequestBuilder(
            baseURL: baseURL,
            defaultHeaders: defaultHeaders,
            encoder: encoder,
            interceptors: interceptors
        )

        let request = try await requestBuilder.build(
            urlPath,
            method: nil,
            headers: headers,
            body: nil,
            queryItems: queryItems
        )
        let task = session.webSocketTask(with: request)
        return WebSocketTask(task: task, encoder: encoder, decoder: decoder)
    }
}
