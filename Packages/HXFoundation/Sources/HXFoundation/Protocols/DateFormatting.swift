//
//  DateFormatting.swift
//  VoyagerAppSwift
//
//  Created by Tsvetan Tsvetanov on 25.08.23.
//

import Foundation

public protocol DateFormatting: Sendable {
    func format(_ date: Date) -> String
    func date(from string: String) -> Date?
}
