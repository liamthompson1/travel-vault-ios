//
//  OrionEventTagBody.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 04.08.2023.
//

import Foundation

struct OrionEventTagBody: Encodable {
    let name: String
    let string: String?
    let number: Int?

    init(name: String, string: String) {
        self.name = name
        self.string = string
        number = nil
    }

    init(name: String, number: Int) {
        self.name = name
        self.number = number
        string = nil
    }
}
