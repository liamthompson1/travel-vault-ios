//
//  NetworkReachabilityMonitor.swift
//  Orion
//
//  Created by Volodymyr Denysov on 14.04.25.
//

import Foundation
import Network

public final class NetworkReachabilityMonitor: Sendable {

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.holidayextras.network-reachability")

    public var isOnline: Bool {
        switch monitor.currentPath.status {
        case .satisfied:
            true
        case .unsatisfied, .requiresConnection:
            false
        @unknown default:
            true
        }
    }

    public init() {
        monitor.start(queue: queue)
    }

    public func onlineState() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            monitor.pathUpdateHandler = { path in
                switch path.status {
                case .satisfied:
                    continuation.yield(true)
                case .unsatisfied, .requiresConnection:
                    continuation.yield(false)
                @unknown default:
                    continuation.yield(true)
                }
            }

            continuation.onTermination = { @Sendable [monitor] _ in
                monitor.pathUpdateHandler = nil
            }
        }
    }
}
