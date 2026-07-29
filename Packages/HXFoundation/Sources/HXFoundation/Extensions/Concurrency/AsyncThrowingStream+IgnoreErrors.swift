//
//  AsyncThrowingStream+IgnoreErrors.swift
//  HXFoundation
//
//  Created by Adam Cocking on 28/07/2025.
//

import Foundation

public extension AsyncThrowingStream where Element: Sendable, Failure == Error {

    func ignoreErrors() -> AsyncStream<Element> {
        AsyncStream { continuation in
            let task = Task {
                do {
                    for try await element in self {
                        continuation.yield(element)
                    }
                } catch {}

                continuation.finish()
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
