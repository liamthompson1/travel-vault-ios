//
//  OrionAnalyticsEvent.swift
//  Orion
//
//  Created by Volodymyr Denysov on 10.04.25.
//

import HXFoundation

struct OrionAnalyticsEvent: Sendable {
    let id: UUID
    let event: OrionEvent
    let timestamp: Date
    let userId: String?
    let visitorId: String
    let sessionId: String
    let pageInfo: OrionEventPageInfo
    let agentCode: AgentCode
    let userAgent: String
    let screen: ScreenSize?
    let language: LanguageIdentifier
}

struct ScreenSize: Sendable, Codable {
    let width: CGFloat
    let height: CGFloat
}
