//
//  OrionEventPageSystem.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 09.08.2023.
//

import Foundation

// https://github.com/holidayextras/data-platform-message-schemas/blob/staging/schemas/common/page_system/v1.1.2/schema.json

public enum OrionEventPageSystem: String, Codable, Sendable {
    case account
    case countdownApp = "countdownapp"
    case easterEgg = "easter_egg"
    case landing
    case manageBooking = "manage_booking"
    case information
    case heha
    // Experimental — native new-trip wizard (not yet in schema).
    case nativeWizard = "native-wizard"
}
