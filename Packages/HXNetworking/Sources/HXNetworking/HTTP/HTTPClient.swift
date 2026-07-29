//
//  HTTPClient.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 06.07.2023.
//

import Foundation

public final class HTTPClient<ErrorResponse: HTTPClientErrorResponse>: Sendable {

    private let session: URLSession
    private let requestBuilder: URLRequestBuilder
    private let baseURL: URL?
    private let decoder: JSONDecoder
    private let responseParser: ResponseParser

    public init(
        baseURL: URL? = nil,
        configuration: URLSessionConfiguration = .default,
        headers: [String: String] = [:],
        encoder: JSONEncoder = JSONEncoder(),
        decoder: JSONDecoder = JSONDecoder(),
        interceptors: [URLRequestInterceptor] = [],
        responseParser: ResponseParser
    ) {
        requestBuilder = URLRequestBuilder(
            baseURL: baseURL,
            defaultHeaders: headers,
            encoder: encoder,
            interceptors: interceptors
        )

        self.baseURL = baseURL
        self.decoder = decoder
        self.responseParser = responseParser

        session = URLSession(configuration: configuration)
    }

    // MARK: - Response parsing

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws(HTTPClientError<ErrorResponse>) -> T {
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw .decoding(raw: error, data: data)
        }
    }

    // MARK: - HTTP Request

    private func performRequest<Response: Decodable>(
        _ request: URLRequest
    ) async throws(HTTPClientError<ErrorResponse>) -> Response {
        let response: (data: Data, raw: URLResponse)

        do {
            response = try await session.data(for: request)
        } catch {
            if let errorCode = (error as? URLError)?.code,
               errorCode.isUnreachable {
                throw .unreachableHost
            } else {
                throw .request(raw: error)
            }
        }

        let responseResult = responseParser.parse(httpUrlResponse: response.raw as? HTTPURLResponse)

        switch responseResult {
        case .success:
            return try decode(Response.self, from: response.data)
        case .error:
            let errorResponse = try decode(ErrorResponse.self, from: response.data)
            throw .server(response: errorResponse)
        case .notFound:
            throw .notFound
        }
    }

    public func performRequest<Response: Decodable>(
        _ urlPath: String? = nil,
        method: HTTPMethod,
        headers: [String: String] = [:],
        body: Encodable? = nil,
        queryItems: [URLQueryItem] = [],
        allowedCharacterSet: CharacterSet? = nil
    ) async throws(HTTPClientError<ErrorResponse>) -> Response {
        let request: URLRequest

        do {
            request = try await requestBuilder.build(
                urlPath,
                method: method,
                headers: headers,
                body: body,
                queryItems: queryItems,
                allowedCharacterSet: allowedCharacterSet
            )
        } catch {
            throw error.toClientError()
        }

        return try await performRequest(request)
    }

    public func postMultipartFormData<Response: Decodable>(
        _ urlPath: String? = nil,
        headers: [String: String] = [:],
        formFields: [String: String] = [:],
        fileField: MultipartFormFileField? = nil,
        queryItems: [URLQueryItem] = []
    ) async throws(HTTPClientError<ErrorResponse>) -> Response {
        let request: URLRequest

        do {
            request = try await requestBuilder.buildMultipartForm(
                urlPath,
                headers: headers,
                formFields: formFields,
                fileField: fileField,
                queryItems: queryItems
            )
        } catch {
            throw error.toClientError()
        }

        return try await performRequest(request)
    }

    // MARK: - HTTP Streaming

    public func performStreamingRequest(
        _ urlPath: String? = nil,
        method: HTTPMethod,
        headers: [String: String] = [:],
        body: (Encodable & Sendable)? = nil,
        queryItems: [URLQueryItem] = []
    ) -> AsyncThrowingStream<Character, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var headers = headers
                headers["Accept"] = "text/stream"

                do {
                    let request = try await self.requestBuilder.build(
                        urlPath,
                        method: method,
                        headers: headers,
                        body: body,
                        queryItems: queryItems
                    )
                    let client = StreamingClient()

                    for try await char in client.stream(request: request) {
                        continuation.yield(char)
                    }

                    continuation.finish()

                } catch let error as HTTPClientError<ErrorResponse> {
                    continuation.finish(throwing: error)
                } catch {
                    continuation.finish(throwing: HTTPClientError<ErrorResponse>.request(raw: error))
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}

private extension URLRequestBuilderError {

    func toClientError<R: HTTPClientErrorResponse>() -> HTTPClientError<R> {
        switch self {
        case .constructingURL:
            .constructingURL
        case .encoding(let error):
            .encoding(raw: error)
        }
    }
}
