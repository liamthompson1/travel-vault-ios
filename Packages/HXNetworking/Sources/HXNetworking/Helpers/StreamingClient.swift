//
//  StreamingClient.swift
//  HXNetworking
//
//  Created by Adam Cocking on 22/04/2025.
//

import SwiftUI

struct StreamingClient {

    private actor StreamCoordinator {
        var continuation: AsyncThrowingStream<Character, Error>.Continuation?

        func setContinuation(_ continuation: AsyncThrowingStream<Character, Error>.Continuation) {
            self.continuation = continuation
        }

        func yield(data: Data) {
            if let utf8 = String(data: data, encoding: .utf8) {
                for char in utf8 {
                    continuation?.yield(char)
                }
            }
        }

        func finish(error: Error?) {
            if let error {
                continuation?.finish(throwing: error)
            } else {
                continuation?.finish()
            }
        }
    }

    private final class StreamDelegate: NSObject, URLSessionDataDelegate {
        let coordinator: StreamCoordinator

        init(coordinator: StreamCoordinator) {
            self.coordinator = coordinator
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            Task {
                await coordinator.yield(data: data)
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            Task {
                await coordinator.finish(error: error)
            }
        }
    }

    func stream(request: URLRequest) -> AsyncThrowingStream<Character, Error> {
        let coordinator = StreamCoordinator()
        let delegate = StreamDelegate(coordinator: coordinator)

        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)

        return AsyncThrowingStream { continuation in
            Task {
                await coordinator.setContinuation(continuation)
            }
            let task = session.dataTask(with: request)
            task.resume()
        }
    }
}
