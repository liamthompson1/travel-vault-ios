//
//  OrionCustomerState.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 14.08.2023.
//

import Foundation

public enum OrionCustomerState: String, Codable, Sendable {
    case unrecognised
    case recognisedWithEmail = "recognised_with_email"
    case recognisedWithAccount = "recognised_with_account"
    case authenticated
}
