//
//  OrionAnalyticsEventCacheMapper.swift
//  Orion
//
//  Created by Volodymyr Denysov on 14.04.25.
//

import HXFoundation

protocol OrionAnalyticsEventCacheMapper: Sendable {
    func populateEntity(_ entity: OrionAnalyticsEventEntity, withEvent event: OrionAnalyticsEvent) throws(OrionCacheError)
    func entityToDomain(_ entity: OrionAnalyticsEventEntity) throws(OrionCacheError) -> OrionAnalyticsEvent?
}

final class OrionAnalyticsEventCacheMapperImpl: OrionAnalyticsEventCacheMapper {

    private struct UserActionEventMetadata: Codable {
        let actionObject: OrionEventActionObject
    }

    private let jsonEncoder = JSONEncoder()
    private let jsonDecoder = JSONDecoder()
    private let logger: ConsoleLogger

    init(logger: ConsoleLogger) {
        self.logger = logger
    }

    // MARK: - Domain to entity

    func populateEntity(_ entity: OrionAnalyticsEventEntity, withEvent event: OrionAnalyticsEvent) throws(OrionCacheError) {
        entity.id = event.id
        entity.type = event.event.type
        entity.metadata = metadataJSON(from: event)
        entity.timestamp = Date()

        entity.userId = event.userId
        entity.visitorId = event.visitorId
        entity.sessionId = event.sessionId

        entity.agentCode = event.agentCode.rawValue
        entity.userAgent = event.userAgent
        entity.language = event.language.rawValue
        entity.screen = encodedScreenSize(event.screen)
        entity.pageInfo = try encodedPageInfo(event.pageInfo)
    }

    private func metadataJSON(from analyticsEvent: OrionAnalyticsEvent) -> String? {
        switch analyticsEvent.event {
        case .error(let event):
            return encodedMetadata(event)
        case .load:
            return nil
        case .customerState(let state):
            return encodedMetadata(state)
        case .focus(let actionObject),
             .click(let actionObject),
             .capture(let actionObject),
             .autoCapture(let actionObject):
            return encodedMetadata(
                UserActionEventMetadata(actionObject: actionObject)
            )
        }
    }

    private func encodedMetadata(_ metadata: Encodable) -> String? {
        let jsonData: Data

        do {
            jsonData = try jsonEncoder.encode(metadata)
        } catch {
            logger.error("Error encoding analytics event metadata: \(error.localizedDescription)")
            return nil
        }

        return String(data: jsonData, encoding: .utf8)
    }

    private func encodedPageInfo(_ pageInfo: OrionEventPageInfo) throws(OrionCacheError) -> String? {
        let jsonData: Data

        do {
            let pageInfoEntity = OrionEventPageInfoEntity(from: pageInfo)
            jsonData = try jsonEncoder.encode(pageInfoEntity)
        } catch {
            logger.error("Error encoding analytics event page info: \(error.localizedDescription)")
            throw .pageInfoEncoding(raw: error)
        }

        return String(data: jsonData, encoding: .utf8)
    }

    private func encodedScreenSize(_ screenSize: ScreenSize?) -> String? {
        guard let screenSize else { return nil }
        guard let jsonData = try? jsonEncoder.encode(screenSize) else {
            logger.error("Error encoding screen size")
            return nil
        }
        return String(data: jsonData, encoding: .utf8)
    }

    private func decodedScreenSize(_ string: String?) -> ScreenSize? {
        guard let data = string?.data(using: .utf8) else { return nil }
        return try? jsonDecoder.decode(ScreenSize.self, from: data)
    }

    // MARK: - Entity to domain

    func entityToDomain(_ entity: OrionAnalyticsEventEntity) throws(OrionCacheError) -> OrionAnalyticsEvent? {
        guard let id = entity.id,
              let event = try decodedOrionEvent(from: entity),
              let timestamp = entity.timestamp,
              let visitorId = entity.visitorId,
              let sessionId = entity.sessionId,
              let pageInfo = try decodedPageInfo(from: entity),
              let agentCodeString = entity.agentCode,
              let agentCode = AgentCode(rawValue: agentCodeString),
              let userAgent = entity.userAgent,
              let languageString = entity.language,
              let language = LanguageIdentifier(rawValue: languageString) else {
            return nil
        }

        return OrionAnalyticsEvent(
            id: id,
            event: event,
            timestamp: timestamp,
            userId: entity.userId,
            visitorId: visitorId,
            sessionId: sessionId,
            pageInfo: pageInfo,
            agentCode: agentCode,
            userAgent: userAgent,
            screen: decodedScreenSize(entity.screen),
            language: language
        )
    }

    private func decodedOrionEvent(from entity: OrionAnalyticsEventEntity) throws(OrionCacheError) -> OrionEvent? {
        guard let type = entity.type,
              let jsonData = entity.metadata?.data(using: .utf8) else {
            return nil
        }

        do {
            switch type {
            case "error":
                let event = try jsonDecoder.decode(OrionErrorEvent.self, from: jsonData)
                return .error(event)
            case "load":
                return .load
            case "customer_state":
                let customerState = try jsonDecoder.decode(OrionCustomerState.self, from: jsonData)
                return .customerState(customerState)
            case "focus":
                let metadata = try jsonDecoder.decode(UserActionEventMetadata.self, from: jsonData)
                return .focus(metadata.actionObject)
            case "click":
                let metadata = try jsonDecoder.decode(UserActionEventMetadata.self, from: jsonData)
                return .click(metadata.actionObject)
            case "capture":
                let metadata = try jsonDecoder.decode(UserActionEventMetadata.self, from: jsonData)
                return .capture(metadata.actionObject)
            case "auto_capture":
                let metadata = try jsonDecoder.decode(UserActionEventMetadata.self, from: jsonData)
                return .autoCapture(metadata.actionObject)
            default:
                return nil
            }
        } catch {
            logger.error("Error decoding analytics event metadata: \(error.localizedDescription)")
            throw .metadataDecoding(raw: error)
        }
    }

    private func decodedPageInfo(from entity: OrionAnalyticsEventEntity) throws(OrionCacheError) -> OrionEventPageInfo? {
        guard let data = entity.pageInfo?.data(using: .utf8) else {
            return nil
        }

        do {
            let pageInfoEntity = try jsonDecoder.decode(OrionEventPageInfoEntity.self, from: data)
            return pageInfoEntity.toDomain()
        } catch {
            logger.error("Error decoding analytics event page info: \(error.localizedDescription)")
            throw .pageInfoDecoding(raw: error)
        }
    }
}

private extension OrionEventPageInfoEntity {

    init(from domainModel: OrionEventPageInfo) {
        id = domainModel.id
        type = domainModel.type
        system = domainModel.system
        resource = OrionResourceEntity(from: domainModel.resource)
        productType = domainModel.productType
    }

    func toDomain() -> OrionEventPageInfo {
        OrionEventPageInfo(
            type: type,
            system: system,
            resource: resource.toDomain(),
            productType: productType
        )
    }
}

private extension OrionResourceEntity {

    init(from domainModel: OrionResource) {
        self.protocol = domainModel.protocol
        domain = domainModel.domain
        path = domainModel.path
        search = domainModel.search
        hash = domainModel.hash
        params = domainModel.params.map { OrionKeyValueEntity(from: $0) }
    }

    func toDomain() -> OrionResource {
        OrionResource(
            protocol: `protocol`,
            domain: domain,
            path: path,
            search: search,
            hash: hash,
            params: params.map { $0.toDomain() }
        )
    }
}

private extension OrionKeyValueEntity {

    func toDomain() -> OrionKeyValue {
        OrionKeyValue(key: key, value: value)
    }

    init(from domainModel: OrionKeyValue) {
        key = domainModel.key
        value = domainModel.value
    }
}
