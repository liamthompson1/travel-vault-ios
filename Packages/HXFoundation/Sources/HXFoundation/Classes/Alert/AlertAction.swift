//
//  AlertAction.swift
//  VoyagerAppSwift
//
//  Created by Tsvetan Tsvetanov on 26.09.23.
//

import Foundation
import SwiftUI

@MainActor
public struct AlertAction: Identifiable {
    public enum `Type` {
        case destructive
        case cancel
        case `default`
    }

    public static func `default`(
        title: LocalizedStringKey,
        action: (() -> Void)? = nil
    ) -> AlertAction {
        AlertAction(
            type: .default,
            title: title,
            action: action
        )
    }

    public static func cancel(
        title: LocalizedStringKey,
        action: (() -> Void)? = nil
    ) -> AlertAction {
        AlertAction(
            type: .cancel,
            title: title,
            action: action
        )
    }

    public static func destructive(
        title: LocalizedStringKey,
        action: (() -> Void)? = nil
    ) -> AlertAction {
        AlertAction(
            type: .destructive,
            title: title,
            action: action
        )
    }

    public let id = UUID()
    public let type: `Type`
    public let title: LocalizedStringKey
    public let action: (() -> Void)?

    public init(
        type: Type,
        title: LocalizedStringKey,
        action: (() -> Void)? = nil
    ) {
        self.type = type
        self.title = title
        self.action = action
    }
}
