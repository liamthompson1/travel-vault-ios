//
//  OrionAnalyticsEventRepository.swift
//  Orion
//
//  Created by Volodymyr Denysov on 7.04.25.
//

import HXFoundation
import HXNetworking

protocol OrionAnalyticsEventRepository: Sendable {
    func log(_ analyticsEvent: OrionAnalyticsEvent) async throws(OrionError)
    func synchronize(completionHandler: (@Sendable () -> Void)?) async
}

actor OrionAnalyticsEventRepositoryImpl: OrionAnalyticsEventRepository {

    private let api: OrionAPI
    private let cache: OrionAnalyticsEventCacheDataSource?
    private let networkMonitor: NetworkReachabilityMonitor
    private let logger: ConsoleLogger
    private var synchronizationTask: Task<Void, Never>?

    init(
        apiDataSource: OrionAPI,
        cacheDataSource: OrionAnalyticsEventCacheDataSource?,
        networkReachabilityMonitor: NetworkReachabilityMonitor,
        logger: ConsoleLogger
    ) {
        api = apiDataSource
        cache = cacheDataSource
        networkMonitor = networkReachabilityMonitor
        self.logger = logger
    }

    deinit {
        synchronizationTask?.cancel()
        synchronizationTask = nil
    }

    func log(_ analyticsEvent: OrionAnalyticsEvent) async throws(OrionError) {
        guard networkMonitor.isOnline else {
            try await addToCache(analyticsEvent)
            return
        }

        do {
            _ = try await api.submitEvent(analyticsEvent, isCache: false)
        } catch {
            try await addToCache(analyticsEvent)
            throw .apiRequest(raw: error)
        }
    }

    private func addToCache(_ analyticsEvent: OrionAnalyticsEvent) async throws(OrionError) {
        do {
            try await cache?.add(analyticsEvent)
        } catch {
            throw .addingToCache(raw: error)
        }
    }

    func synchronize(completionHandler: (@Sendable () -> Void)?) {
        guard synchronizationTask == nil, networkMonitor.isOnline else {
            completionHandler?()
            return
        }

        synchronizationTask = Task.detached(priority: .background) { [weak self] in
            defer {
                completionHandler?()
            }

            guard let self, let cache else {
                return
            }

            let events: [OrionAnalyticsEvent]

            do {
                events = try await cache.fetch()
            } catch {
                logger.error("Error fetching analytics events during synchronization: \(error)")
                return
            }

            logger.info("Starting synchronization for \(events.count) events")

            for event in events {
                logger.debug("Submitting an event with id \(event.id)")

                do {
                    _ = try await self.api.submitEvent(event, isCache: true)
                } catch {
                    logger.error("Error submitting an event during synchronization: \(error)")
                    continue
                }

                do {
                    try await cache.delete(withId: event.id)
                    logger.debug("Deleted event with id \(event.id) from cache")
                } catch {
                    logger.error("Error deleting a synchronized event: \(error)")
                }
            }

            logger.info("Ended events synchronization")

            await terminateSynchronization()
        }
    }

    private func terminateSynchronization() {
        synchronizationTask?.cancel()
        synchronizationTask = nil
    }
}
