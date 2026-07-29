//
//  OrionAnalyticsEngine.swift
//
//
//  Created by Volodymyr Denysov on 07.08.2024.
//

import Combine
import Foundation

@OrionActor
public protocol OrionAnalyticsEngine: AnyObject, Sendable {
    nonisolated var sessionId: String { get }
    nonisolated var sessionIdPublisher: AnyPublisher<String, Never> { get }
    nonisolated var visitorId: String { get }
    nonisolated var agentCode: AgentCode { get }
    nonisolated var pageInfoProvider: OrionEventPageInfoProvider? { get set }

    func identify(_ id: String?)
    func logEvent(_ event: OrionEvent)
    func logEvent(_ event: OrionEvent, pageInfo: OrionEventPageInfo)
    func submitFeedback(_ feedback: String, url: URL?) async throws(OrionError)
    func setSessionAgentCode(_ agentCode: AgentCode?)
    func setContextAgentCode(_ agentCode: AgentCode?)
}
