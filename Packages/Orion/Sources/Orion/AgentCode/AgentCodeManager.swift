//
//  AgentCodeManager.swift
//  VoyagerAppSwift
//
//  Created by Adam Cocking on 18/03/2024.
//

import Foundation

protocol AgentCodeManager: Sendable {
    var agentCode: AgentCode { get }

    func setIsAuthenticated(_ value: Bool)
    func setSessionAgentCode(_ agentCode: AgentCode?)
    func setContextAgentCode(_ agentCode: AgentCode?)
}

final class AgentCodeManagerImpl: AgentCodeManager, @unchecked Sendable {

    private var agentCodeOverride: AgentCode?
    private var contextAgentCode: AgentCode?
    private var isAuthenticated = false

    var agentCode: AgentCode {
        if let agentCode = contextAgentCode {
            return agentCode
        }

        if let agentCode = agentCodeOverride {
            return agentCode
        }

        return isAuthenticated ? .defaultAuth : .defaultUnauth
    }

    func setSessionAgentCode(_ agentCode: AgentCode?) {
        agentCodeOverride = agentCode
    }

    /// Screen-scoped agent code (e.g. the trip currently on screen). Takes
    /// precedence over a session override while set — a trip's attribution
    /// sticks while viewing it; nil clears it.
    func setContextAgentCode(_ agentCode: AgentCode?) {
        contextAgentCode = agentCode
    }

    func setIsAuthenticated(_ value: Bool) {
        isAuthenticated = value
    }
}
