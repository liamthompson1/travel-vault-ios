//
//  Configurable.swift
//
//
//  Created by Filippo Minelle on 15/09/2023.
//

import Foundation

@MainActor
public protocol Configurable {
    func configure()
}

@MainActor
public struct Configurables: Configurable {

    // MARK: - Properties

    let configurables: [Configurable]

    // MARK: - Init

    public init(_ configurables: [Configurable]) {
        self.configurables = configurables
    }

    // MARK: - Configurable

    public func configure() {
        configurables.forEach { $0.configure() }
    }
}
