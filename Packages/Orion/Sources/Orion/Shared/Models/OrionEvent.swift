//
//  OrionEvent.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 14.08.2023.
//

import Foundation

public enum OrionEvent: Sendable {
    case error(OrionErrorEvent)
    case load
    case customerState(OrionCustomerState)
    case focus(OrionEventActionObject)
    case click(OrionEventActionObject)
    case capture(OrionEventActionObject)
    case autoCapture(OrionEventActionObject)

    var type: String {
        switch self {
        case .error:
            "error"
        case .load:
            "load"
        case .customerState:
            "customer_state"
        case .focus:
            "focus"
        case .click:
            "click"
        case .capture:
            "capture"
        case .autoCapture:
            "auto_capture"
        }
    }
}
