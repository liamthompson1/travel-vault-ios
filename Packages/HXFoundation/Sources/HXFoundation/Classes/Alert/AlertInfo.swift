//
//  AlertInfo.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 29.08.2023.
//

import SwiftUI

@MainActor
public struct AlertInfo: Equatable {

    public nonisolated static func == (lhs: AlertInfo, rhs: AlertInfo) -> Bool {
        lhs.id == rhs.id
    }

    public static let genericError = AlertInfo(
        message: "Something went wrong",
        actions: [.default(title: "OK")]
    )

    let id: UUID = .init()
    public let title: LocalizedStringKey?
    public let message: LocalizedStringKey
    public let actions: [AlertAction]

    public init(
        title: LocalizedStringKey? = nil,
        message: LocalizedStringKey,
        actions: [AlertAction]
    ) {
        self.title = title
        self.message = message
        self.actions = actions
    }
}
