//
//  OrionEngine.swift
//
//
//  Created by Volodymyr Denysov on 07.08.2024.
//

import HXFoundation
import HXNetworking

public enum OrionEngine {

    private nonisolated(unsafe) static var engine: OrionAnalyticsEngine?

    public static var shared: OrionAnalyticsEngine {
        if let engine {
            engine
        } else {
            fatalError("The Orion engine hasn't been configured. Did you forget to call OrionEngine::configure?")
        }
    }

    public static var currentSessionId: String? {
        engine?.sessionId
    }

    /// Overrides the session agent code from a raw string (e.g. an affiliate
    /// `agentCode` carried on a deep link). No-ops when the engine isn't
    /// configured yet, or when the value is `nil` or not a valid agent code — so
    /// a missing/garbled value can never wipe an agent code set earlier this
    /// session.
    @OrionActor
    public static func setSessionAgentCode(_ rawValue: String?) {
        guard let engine,
              let rawValue,
              let agentCode = AgentCode(rawValue: rawValue) else { return }

        engine.setSessionAgentCode(agentCode)
    }

    /// Sets or clears the screen-scoped agent code (e.g. the trip currently
    /// on screen). Takes precedence over a session override while set —
    /// a trip's attribution sticks while viewing it. Unlike the session
    /// override, nil explicitly clears the context.
    @OrionActor
    public static func setContextAgentCode(_ rawValue: String?) {
        guard let engine else { return }
        engine.setContextAgentCode(rawValue.flatMap { AgentCode(rawValue: $0) })
    }

    @OrionActor
    public static func configure(_ config: OrionConfig) {
        let logger = LoggerFactory.make(with: config.loggingFlags)
        let secureStorage = KeychainStorage(logger: logger)

        let client = HTTPClientFactory.create(for: config.environment)
        let apiMapper = OrionAPIMapperImpl(
            environment: config.environment,
            serviceName: config.serviceName
        )
        let apiDataSource = OrionAPIImpl(httpClient: client, apiMapper: apiMapper)

        let networkMonitor = NetworkReachabilityMonitor()

        let repository = OrionAnalyticsEventRepositoryImpl(
            apiDataSource: apiDataSource,
            cacheDataSource: nil,
            networkReachabilityMonitor: networkMonitor,
            logger: logger
        )

        engine = OrionAnalyticsEngineImpl(
            repository: repository,
            secureStorage: secureStorage,
            languageProvider: LanguageManager(),
            agentCodeManager: AgentCodeManagerImpl(),
            networkReachabilityMonitor: networkMonitor,
            logger: logger,
            initialSessionId: config.initialSessionId
        )
    }

}
