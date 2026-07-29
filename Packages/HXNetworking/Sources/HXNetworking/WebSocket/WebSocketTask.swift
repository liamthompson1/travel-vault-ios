//
//  WebSocketTask.swift
//  HXNetworking
//
//  Created by Volodymyr Denysov on 30.10.24.
//

import Foundation

public final class WebSocketTask<InMessage: Decodable & Sendable, OutMessage: Encodable & Sendable>:
    NSObject, URLSessionTaskDelegate, @unchecked Sendable {

    private let socket: URLSessionWebSocketTask
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private var socketTask: Task<Void, Never>?

    private let messagesContinuation: AsyncThrowingStream<InMessage, Error>.Continuation
    public let messages: AsyncThrowingStream<InMessage, Error>

    private var hasTerminated = false

    init(
        task: URLSessionWebSocketTask,
        encoder: JSONEncoder,
        decoder: JSONDecoder
    ) {
        socket = task
        self.encoder = encoder
        self.decoder = decoder

        (messages, messagesContinuation) = AsyncThrowingStream<InMessage, Error>.makeStream()

        super.init()

        socket.delegate = self
    }

    deinit {
        terminateStream()
    }

    private func receiveMessage() async {
        do {
            let message = try await socket.receive()

            switch message {
            case .string(let text):
                guard let data = text.data(using: .utf8) else {
                    terminateStream(withError: .invalidResponse)
                    return
                }

                do {
                    let response = try decoder.decode(InMessage.self, from: data)
                    messagesContinuation.yield(response)
                    await receiveMessage()
                } catch {
                    terminateStream(withError: .decoding(raw: error, data: data))
                }

            case .data:
                terminateStream(withError: .invalidResponse)

            @unknown default:
                terminateStream(withError: .invalidResponse)
            }
        } catch {
            terminateStream(withError: .streamError(raw: error))
        }
    }

    private func terminateStream(withError error: WebSocketTaskError? = nil) {
        messagesContinuation.finish(throwing: error)

        socketTask?.cancel()
        socketTask = nil

        switch error {
        case .terminated, .streamError, .encoding:
            socket.cancel(with: .abnormalClosure, reason: nil)
        case .invalidResponse, .decoding:
            socket.cancel(with: .invalidFramePayloadData, reason: nil)
        case nil:
            socket.cancel(with: .normalClosure, reason: nil)
        }

        hasTerminated = true
    }

    public func start() throws(WebSocketTaskError) {
        guard !hasTerminated else {
            throw .terminated
        }

        socket.resume()

        socketTask = Task {
            await receiveMessage()
        }
    }

    public func terminate() {
        terminateStream(withError: nil)
    }

    public func sendMessage(_ message: String) async throws(WebSocketTaskError) {
        do {
            try await socket.send(.string(message))
        } catch {
            throw .streamError(raw: error)
        }
    }

    public func sendMessage(_ message: OutMessage) async throws(WebSocketTaskError) {
        let body: Data

        do {
            body = try encoder.encode(message)
        } catch {
            throw .encoding(raw: error)
        }

        do {
            try await socket.send(.data(body))
        } catch {
            throw .streamError(raw: error)
        }
    }

    // MARK: - URLSessionTaskDelegate

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        terminateStream(withError: .streamError(raw: error))
    }
}
