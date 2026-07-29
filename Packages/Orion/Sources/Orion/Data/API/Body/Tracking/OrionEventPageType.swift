//
//  OrionEventPageType.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 09.08.2023.
//

import Foundation

// https://github.com/holidayextras/data-platform-message-schemas/blob/staging/schemas/common/page_type/v1.4.9/schema.json

public struct OrionEventPageType: RawRepresentable, Sendable, Equatable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let viewBookings = OrionEventPageType(rawValue: "view_bookings")
    public static let bookingDetails = OrionEventPageType(rawValue: "booking_details")
    public static let bookingActions = OrionEventPageType(rawValue: "booking_actions")
    public static let accountLogin = OrionEventPageType(rawValue: "account_login")
    public static let account = OrionEventPageType(rawValue: "account")
    public static let yourTrips = OrionEventPageType(rawValue: "your_trips")
    public static let tripDetails = OrionEventPageType(rawValue: "trip_details")
    public static let tripPlanner = OrionEventPageType(rawValue: "trip_planner")
    public static let support = OrionEventPageType(rawValue: "support")
    public static let informationFeedbackForm = OrionEventPageType(rawValue: "information_feedback_form")
    public static let home = OrionEventPageType(rawValue: "home")
    public static let hehaResults = OrionEventPageType(rawValue: "heha_results")

    // MARK: - Experimental — onboarding wizard steps (not yet in schema)
    public static let onboardingLocation = OrionEventPageType(rawValue: "onboarding_location")
    public static let onboardingProducts = OrionEventPageType(rawValue: "onboarding_products")
    public static let onboardingFrequency = OrionEventPageType(rawValue: "onboarding_frequency")
    public static let onboardingCompanions = OrionEventPageType(rawValue: "onboarding_companions")

    // MARK: - Experimental — new trip wizard steps (not yet in schema)
    public static let newTripName = OrionEventPageType(rawValue: "new_trip_name")
    public static let newTripDepartureAirport = OrionEventPageType(rawValue: "new_trip_departure_airport")
    public static let newTripDepartureDate = OrionEventPageType(rawValue: "new_trip_departure_date")
    public static let newTripReturnDate = OrionEventPageType(rawValue: "new_trip_return_date")
    public static let newTripOutboundFlight = OrionEventPageType(rawValue: "new_trip_outbound_flight")
    public static let newTripReturnFlight = OrionEventPageType(rawValue: "new_trip_return_flight")
    public static let newTripSummary = OrionEventPageType(rawValue: "new_trip_summary")
}

extension OrionEventPageType: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        rawValue = try container.decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
