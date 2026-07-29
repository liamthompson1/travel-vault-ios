//
//  OrionEventMetaBody.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 02.08.2023.
//

import Foundation

enum OrionEnvironmentBody: String, Encodable {
    case production
    case staging
    case test
    case development
}

enum OrionDataContext: String, Encodable {
    case collectorStreaming = "collector__streaming"
    case paymentStreaming = "payment__streaming"
    case fraudStreaming = "fraud__streaming"
    case financeStreaming = "finance__streaming"
}

struct OrionEventMetaEventBody: Encodable {
    let type: String
    let isClient: String? = nil
    let generator = "client"
    let service = "hxmobileapp"
    let organisation: String?
    let environment: OrionEnvironmentBody
    let dataContext: OrionDataContext? = .collectorStreaming // Might be not needed, otherwise collector__streaming always
    let sourceIp: String? = nil
    let schemaVersion: String
    let published: Date
    let collected: Date? = nil
    let collectionDigest: String? = nil
    let id: String? = nil
    let namespaces: [String] = []
}

struct OrionEventMetaLogBody: Encodable {
    let system = "publisher"
    let key = "version"
    let value = "app9.8.7" // Version of the Orion service. Ask Ollie
    let timestamp: Date
}

struct OrionEventMetaBody: Encodable {
    let event: OrionEventMetaEventBody
    let log: [OrionEventMetaLogBody]
}
