//
//  OrionSessionID.swift
//
//
//  Created by Volodymyr Denysov on 07.08.2024.
//

import Foundation

struct OrionSessionID: Sendable {

    private let dateCreated: Date

    let id: String

    init(id: String = UUID.orionUUIDString(), dateCreated: Date = Date()) {
        self.id = id
        self.dateCreated = dateCreated
    }

    var isExpired: Bool {
        let secondsInDay: TimeInterval = 86400
        let timeElapsed = Date.now.timeIntervalSince1970 - dateCreated.timeIntervalSince1970
        return timeElapsed > secondsInDay
    }
}
