//
//  OrionEventTrackingBody.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 03.08.2023.
//

import Foundation

// Some of the properties are optional based on the schema version
// and the schema version of tracking is different for events

struct OrionEventTrackingBody: Encodable {

    private enum CodingKeys: CodingKey {
        case visitorId
        case sessionId
        case pageId
        case pageActionId
        case pageType
        case pageSystem
        case pageProductType
        case agentCode
        case browser
        case lang
        case screen
        case tags
    }

    /// Persisted UUID of device
    let visitorId: String

    /// UUID per app launch. Expires in 24 hours
    let sessionId: String

    /// UUID of screen generated upon navigation
    let pageId: String
    let pageActionId: String

    let pageType: OrionEventPageType
    let pageSystem: OrionEventPageSystem
    let pageProductType: OrionEventProductType?

    // 1. Has a hardcoded default value.
    // 2. if not authenticated = MBAP1 if authenticateed = MBDS1
    // 3. HEHA, also TRIPM if using heha
    // 4. Deeplinks might set an agent code (expires)
    // 5. Split test code
    // 6. Push notificaiton might set an agent code if tapped
    // Lots of cases, needs discussion
    let agentCode: String

    let browser: OrionEventBrowserBody
    let lang: String
    let screen: ScreenSize

    // Discuss with Sam what should be tracked
    // Events on RN app that have some runtime tags: load view click
    let tags: [OrionEventTagBody]

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(visitorId, forKey: .visitorId)
        try container.encode(sessionId, forKey: .sessionId)
        try container.encode(pageId, forKey: .pageId)
        try container.encode(pageActionId, forKey: .pageActionId)
        try container.encode(pageType, forKey: .pageType)
        try container.encode(pageSystem, forKey: .pageSystem)
        try container.encode(pageProductType, forKey: .pageProductType)
        try container.encode(agentCode, forKey: .agentCode)
        try container.encode(browser, forKey: .browser)
        try container.encode(lang, forKey: .lang)
        try container.encode(screen, forKey: .screen)
        try container.encode(tags, forKey: .tags)
    }
}
