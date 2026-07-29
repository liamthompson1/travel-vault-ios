//
//  URLRequestBuilder.swift
//  HXNetworking
//
//  Created by Volodymyr Denysov on 6.11.24.
//

import Foundation

struct URLRequestBuilder {

    private let baseURL: URL?
    private let defaultHeaders: [String: String]
    private let encoder: JSONEncoder
    private let interceptors: [URLRequestInterceptor]

    init(
        baseURL: URL?,
        defaultHeaders: [String: String],
        encoder: JSONEncoder,
        interceptors: [URLRequestInterceptor]
    ) {
        self.baseURL = baseURL
        self.defaultHeaders = defaultHeaders
        self.encoder = encoder
        self.interceptors = interceptors
    }

    private func constructURL(
        forPath urlPath: String?,
        withQuery queryItems: [URLQueryItem],
        allowedCharacterSet: CharacterSet? = nil
    ) throws(URLRequestBuilderError) -> URL {
        let endpoint: URL? = if let baseURL, let urlPath {
            baseURL.appending(path: urlPath)
        } else if let baseURL {
            baseURL
        } else if let urlPath {
            URL(string: urlPath)
        } else {
            nil
        }

        guard let endpoint else {
            throw URLRequestBuilderError.constructingURL
        }

        guard !queryItems.isEmpty else {
            return endpoint
        }

        if let allowedCharacterSet {
            return try constructManuallyEncodedURL(
                baseURL: endpoint,
                queryItems: queryItems,
                allowedCharacterSet: allowedCharacterSet
            )
        } else {
            return try constructAutomaticallyEncodedURL(
                baseURL: endpoint,
                queryItems: queryItems
            )
        }
    }

    private func constructAutomaticallyEncodedURL(
        baseURL: URL,
        queryItems: [URLQueryItem]
    ) throws(URLRequestBuilderError) -> URL {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.queryItems = queryItems

        guard let finalURL = components?.url else {
            throw URLRequestBuilderError.constructingURL
        }

        return finalURL
    }

    private func constructManuallyEncodedURL(
        baseURL: URL,
        queryItems: [URLQueryItem],
        allowedCharacterSet: CharacterSet
    ) throws(URLRequestBuilderError) -> URL {
        let encodedQuery = queryItems.map { item in
            let name = item.name.addingPercentEncoding(withAllowedCharacters: allowedCharacterSet) ?? ""
            let value = (item.value ?? "").addingPercentEncoding(withAllowedCharacters: allowedCharacterSet) ?? ""
            return "\(name)=\(value)"
        }.joined(separator: "&")

        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.percentEncodedQuery = encodedQuery

        guard let finalURL = components?.url else {
            throw URLRequestBuilderError.constructingURL
        }

        return finalURL
    }

    private func runInterceptors(on request: URLRequest) async -> URLRequest {
        var resultRequest = request

        for interceptor in interceptors {
            resultRequest = await interceptor.adapt(resultRequest)
        }

        return resultRequest
    }

    func build(
        _ urlPath: String?,
        method: HTTPMethod?,
        headers: [String: String],
        body: Encodable?,
        queryItems: [URLQueryItem],
        allowedCharacterSet: CharacterSet? = nil
    ) async throws(URLRequestBuilderError) -> URLRequest {
        let endpoint = try constructURL(
            forPath: urlPath,
            withQuery: queryItems,
            allowedCharacterSet: allowedCharacterSet
        )

        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 10 * 60
        request.httpMethod = method?.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        defaultHeaders
            .merging(headers) { `default`, _ in `default` }
            .forEach { key, value in
                request.setValue(value, forHTTPHeaderField: key)
            }

        if let body {
            do {
                request.httpBody = try encoder.encode(body)
            } catch {
                throw .encoding(raw: error)
            }
        }

        request = await runInterceptors(on: request)
        return request
    }

    func buildMultipartForm(
        _ urlPath: String?,
        headers: [String: String],
        formFields: [String: String],
        fileField: MultipartFormFileField?,
        queryItems: [URLQueryItem]
    ) async throws(URLRequestBuilderError) -> URLRequest {
        let endpoint = try constructURL(forPath: urlPath, withQuery: queryItems)

        let boundary = "Boundary-\(UUID().uuidString)"

        var request = URLRequest(url: endpoint)
        request.httpMethod = HTTPMethod.post.rawValue
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        defaultHeaders
            .merging(headers) { `default`, _ in `default` }
            .forEach { key, value in
                request.setValue(value, forHTTPHeaderField: key)
            }

        let httpBody = NSMutableData()

        for (key, value) in formFields {
            let formField = formField(named: key, value: value, using: boundary)
            httpBody.append(formField)
        }

        if let fileField {
            let dataField = fileFormFieldData(from: fileField, using: boundary)
            httpBody.append(dataField)
        }

        httpBody.append("--\(boundary)--")

        request.httpBody = httpBody as Data

        return request
    }

    private func formField(named name: String, value: String, using boundary: String) -> String {
        var fieldString = "--\(boundary)\r\n"
        fieldString += "Content-Disposition: form-data; name=\"\(name)\"\r\n"
        fieldString += "\r\n"
        fieldString += "\(value)\r\n"
        return fieldString
    }

    // swiftlint:disable line_length

    private func fileFormFieldData(from fileField: MultipartFormFileField, using boundary: String) -> Data {
        let data = NSMutableData()
        data.append("--\(boundary)\r\n")
        data.append("Content-Disposition: form-data; name=\"\(fileField.fieldName)\"; filename=\"\(fileField.fileName)\"\r\n")
        data.append("Content-Type: \(fileField.mimeType)\r\n\r\n")
        data.append(fileField.data)
        data.append("\r\n")
        return data as Data
    }

    // swiftlint:enable line_length
}

private extension NSMutableData {

    func append(_ string: String) {
        if let data = string.data(using: .utf8) {
            append(data)
        }
    }
}
