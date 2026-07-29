//
//  OrionAnalyticsEngineImpl.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 02.08.2023.
//

@preconcurrency import Combine
import HXFoundation
import HXNetworking
import UIKit
import WebKit

@OrionActor
final class OrionAnalyticsEngineImpl: OrionAnalyticsEngine {

    private enum Constants {
        static let visitorIdStorageKey = "orionVisitorId"
        static let syncBackgroundTaskName = "OrionSynchronization"
    }

    private let repository: OrionAnalyticsEventRepository
    private let languageProvider: LanguageProvider
    private let agentCodeManager: AgentCodeManager
    private let networkMonitor: NetworkReachabilityMonitor
    private let logger: ConsoleLogger

    private var userAgent: String?
    private var userId: String?

    private var appWillEnterForegroundTask: Task<Void, Never>?
    private var networkReachabilityTask: Task<Void, Never>?
    private var timerTask: Task<Void, Never>?

    private var isOnline: Bool
    private var currentPageInfo: OrionEventPageInfo?

    private nonisolated let sessionIdSubject: CurrentValueSubject<OrionSessionID, Never>

    nonisolated var sessionId: String {
        sessionIdSubject.value.id
    }

    nonisolated var sessionIdPublisher: AnyPublisher<String, Never> {
        sessionIdSubject.map(\.id).eraseToAnyPublisher()
    }

    nonisolated let visitorId: String

    nonisolated var agentCode: AgentCode {
        agentCodeManager.agentCode
    }

    nonisolated(unsafe) weak var pageInfoProvider: OrionEventPageInfoProvider?

    init(
        repository: OrionAnalyticsEventRepository,
        secureStorage: KeychainStorage,
        languageProvider: LanguageProvider,
        agentCodeManager: AgentCodeManager,
        networkReachabilityMonitor: NetworkReachabilityMonitor,
        logger: ConsoleLogger,
        initialSessionId: String?
    ) {
        self.repository = repository
        self.languageProvider = languageProvider
        self.agentCodeManager = agentCodeManager
        networkMonitor = networkReachabilityMonitor
        self.logger = logger
        sessionIdSubject = CurrentValueSubject<OrionSessionID, Never>(
            OrionSessionID(id: initialSessionId ?? UUID.orionUUIDString())
        )
        isOnline = networkReachabilityMonitor.isOnline

        if let id = try? secureStorage.value(for: Constants.visitorIdStorageKey) {
            visitorId = id
        } else {
            visitorId = UUID.orionUUIDString()
            try? secureStorage.set(visitorId, for: Constants.visitorIdStorageKey)
        }

        addAppWillEnterForegroundObserver()
        addNetworkReachabilityObserver()

        startSyncTimer()
    }

    deinit {
        appWillEnterForegroundTask?.cancel()
        appWillEnterForegroundTask = nil

        networkReachabilityTask?.cancel()
        networkReachabilityTask = nil

        timerTask?.cancel()
        timerTask = nil
    }

    private func startSyncTimer() {
        guard timerTask == nil else {
            return
        }

        timerTask = Task {
            try? await Task.sleep(for: .seconds(5))

            await repository.synchronize {
                Task { @OrionActor in
                    self.timerTask?.cancel()
                    self.timerTask = nil
                }
            }
        }
    }

    private func addAppWillEnterForegroundObserver() {
        appWillEnterForegroundTask?.cancel()
        appWillEnterForegroundTask = nil

        appWillEnterForegroundTask = Task {
            let sequence = NotificationCenter.default
                .notifications(named: UIApplication.willEnterForegroundNotification)
                .dropFirst()
                .map { _ in () }

            for await _ in sequence {
                if sessionIdSubject.value.isExpired {
                    sessionIdSubject.value = OrionSessionID()
                }

                startSyncTimer()
            }
        }
    }

    private func addNetworkReachabilityObserver() {
        networkReachabilityTask?.cancel()
        networkReachabilityTask = nil

        networkReachabilityTask = Task {
            for await isOnline in networkMonitor.onlineState() {
                if !self.isOnline, isOnline {
                    await repository.synchronize(completionHandler: nil)
                }
                self.isOnline = isOnline
            }
        }
    }

    private func userAgent() async -> String {
        if let userAgent {
            return userAgent
        } else {
            let userAgent = await MainActor.run {
                if let webViewUserAgent = WKWebView().value(forKey: "userAgent") as? String {
                    webViewUserAgent
                } else {
                    switch UIDevice.current.userInterfaceIdiom {
                    case .pad:
                        "tablet"
                    default:
                        "mobile"
                    }
                }
            }

            self.userAgent = userAgent
            return userAgent
        }
    }

    private func submitEvent(_ event: OrionEvent, pageInfo: OrionEventPageInfo? = nil) async throws(OrionError) {
        let resolvedPageInfo: OrionEventPageInfo
        if case .load = event {
            // Load events always use the provided page info or fetch fresh — establishing the new page id
            if let pageInfo {
                resolvedPageInfo = pageInfo
            } else {
                guard let info = await pageInfoProvider?.pageInfo() else {
                    throw .pageInfoNotProvided
                }
                resolvedPageInfo = info
            }
        } else {
            // Non-load events use the explicitly passed pageInfo when provided — callers
            // source it from CurrentPageTracker which is updated synchronously, so it is
            // always current. Falling back to currentPageInfo (set asynchronously by the
            // last load task) risks attaching the event to the wrong page if a load and a
            // non-load event race.
            if let pageInfo {
                resolvedPageInfo = pageInfo
            } else if let current = currentPageInfo {
                resolvedPageInfo = current
            } else {
                guard let info = await pageInfoProvider?.pageInfo() else {
                    throw .pageInfoNotProvided
                }
                resolvedPageInfo = info
            }
        }

        let userAgent = await userAgent()

        let screenSize = await MainActor.run {
            let screen = UIScreen.main.bounds.size
            return ScreenSize(width: screen.width, height: screen.height)
        }

        let analyticsEvent = OrionAnalyticsEvent(
            id: UUID(),
            event: event,
            timestamp: Date(),
            userId: userId,
            visitorId: visitorId,
            sessionId: sessionId,
            pageInfo: resolvedPageInfo,
            agentCode: agentCodeManager.agentCode,
            userAgent: userAgent,
            screen: screenSize,
            language: languageProvider.currentSupportedLang()
        )

        if case .load = event {
            currentPageInfo = resolvedPageInfo
        }

        try await repository.log(analyticsEvent)
    }

    // MARK: - Public

    func identify(_ id: String?) {
        userId = id

        let isAuthenticated = (id != nil)
        agentCodeManager.setIsAuthenticated(isAuthenticated)
    }

    func logEvent(_ event: OrionEvent) {
        Task { [weak self] in
            do {
                try await self?.submitEvent(event)
            } catch {
                self?.logger.error("Error logging analytics event to Orion: \(error)")
            }
        }
    }

    func logEvent(_ event: OrionEvent, pageInfo: OrionEventPageInfo) {
        Task { [weak self] in
            do {
                try await self?.submitEvent(event, pageInfo: pageInfo)
            } catch {
                self?.logger.error("Error logging analytics event to Orion: \(error)")
            }
        }
    }

    func submitFeedback(_ feedback: String, url: URL?) async throws(OrionError) {
        try await submitEvent(
            .capture(.init(name: "feedback_modal_url", value: url?.absoluteString))
        )
        try await submitEvent(
            .capture(.init(name: "feedback_modal_send", value: feedback))
        )
    }

    func setContextAgentCode(_ agentCode: AgentCode?) {
        agentCodeManager.setContextAgentCode(agentCode)
    }

    func setSessionAgentCode(_ agentCode: AgentCode?) {
        agentCodeManager.setSessionAgentCode(agentCode)
    }
}
