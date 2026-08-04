//
//  OrionAPIMapper.swift
//  Orion
//
//  Created by Volodymyr Denysov on 10.04.25.
//

import AnyCodable
import HXFoundation

protocol OrionAPIMapper: Sendable {
    func toBody(_ analyticsEvent: OrionAnalyticsEvent, isCache: Bool) -> OrionEventBody
}

final class OrionAPIMapperImpl: OrionAPIMapper {

    private let environment: OrionEnvironment
    private let serviceName: String

    private var bundleId: String {
        Bundle.main.bundleIdentifier ?? "com.holidayextras.orion"
    }

    private var bundleVersion: String {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            version
        } else {
            "1.0"
        }
    }

    init(
        environment: OrionEnvironment,
        serviceName: String = "hxmobileapp"
    ) {
        self.environment = environment
        self.serviceName = serviceName
    }

    func toBody(_ analyticsEvent: OrionAnalyticsEvent, isCache: Bool) -> OrionEventBody {
        let trackingBody = createTrackingBody(forEvent: analyticsEvent, isCache: isCache)
        let metaBody = createMetadataBody(forEvent: analyticsEvent)
        let userBody = OrionEventUserBody(userExternalId: analyticsEvent.userId, tags: [])

        return OrionEventBody(
            meta: metaBody,
            tracking: trackingBody,
            user: userBody,
            metadata: analyticsEvent.metadata
        )
    }

    private func createMetadataBody(forEvent event: OrionAnalyticsEvent) -> OrionEventMetaBody {
        let eventBody = OrionEventMetaEventBody(
            type: event.event.type,
            service: serviceName,
            organisation: event.language.organization,
            environment: environment.toBody(),
            schemaVersion: event.schemaVersion,
            published: event.timestamp
        )

        let logBody = OrionEventMetaLogBody(timestamp: event.timestamp)

        return OrionEventMetaBody(
            event: eventBody,
            log: [logBody]
        )
    }

    private func createTrackingBody(forEvent event: OrionAnalyticsEvent, isCache: Bool) -> OrionEventTrackingBody {
        let mobileTag = OrionEventTagBody(name: "On_Mobile", string: "yes")
        let platformTag = OrionEventTagBody(name: "source_platform_name", string: bundleId)
        let versionTag = OrionEventTagBody(name: "source_platform_version", string: bundleVersion)
        let isOnlineTag = OrionEventTagBody(name: "is_online", string: isCache ? "no" : "yes")
        let browserBody = OrionEventBrowserBody(userAgent: event.userAgent)

        return OrionEventTrackingBody(
            visitorId: event.visitorId,
            sessionId: event.sessionId,
            pageId: event.pageInfo.id,
            pageActionId: UUID.orionUUIDString(),
            pageType: event.pageInfo.type,
            pageSystem: event.pageInfo.system,
            pageProductType: event.pageInfo.productType,
            agentCode: event.agentCode.rawValue,
            browser: browserBody,
            lang: event.language.rawValue,
            screen: event.screen ?? ScreenSize(width: 390, height: 844),
            tags: [
                mobileTag,
                platformTag,
                versionTag,
                isOnlineTag
            ]
        )
    }
}

private extension OrionAnalyticsEvent {

    var schemaVersion: String {
        switch event {
        case .error:
            "v2.4.0"
        case .load:
            "v4.2.0"
        case .customerState:
            "v1.2.0"
        case .focus:
            "v4.3.3"
        case .click:
            "v4.7.0"
        case .capture:
            "v4.5.0"
        case .autoCapture:
            "v4.6.0"
        }
    }

    var metadata: [String: AnyEncodable] {
        switch event {
        case .error(let event):
            return ["error": AnyEncodable(event)]
        case .load:
            return [
                "resource": AnyEncodable(pageInfo.resource),
                "referrer": AnyEncodable(NSNull())
            ]
        case .customerState(let state):
            return ["customer_state": AnyEncodable(state)]
        case .focus(let actionObject):
            return metadata(from: actionObject)
        case .click(let actionObject):
            var data = metadata(from: actionObject)
            data["referrer"] = AnyEncodable(pageInfo.resource)
            return data
        case .capture(let actionObject):
            return metadata(from: actionObject)
        case .autoCapture(let actionObject):
            return metadata(from: actionObject)
        }
    }

    private func metadata(
        from actionObject: OrionEventActionObject
    ) -> [String: AnyEncodable] {
        [
            "action_object": AnyEncodable(actionObject),
            "resource": AnyEncodable(pageInfo.resource)
        ]
    }
}

private extension LanguageIdentifier {

    var organization: String {
        switch self {
        case .en:
            "Holiday Extras Limited"
        case .de:
            "Holiday Extras GmbH"
        }
    }
}

private extension OrionEnvironment {

    func toBody() -> OrionEnvironmentBody {
        switch self {
        case .production:
            .production
        case .staging:
            .staging
        case .test:
            .test
        case .development:
            .development
        }
    }
}
