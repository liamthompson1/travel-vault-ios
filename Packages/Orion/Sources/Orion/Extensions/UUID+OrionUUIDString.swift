//
//  UUID+OrionUUIDString.swift
//
//
//  Created by Volodymyr Denysov on 07.08.2024.
//

import HXFoundation

extension UUID {

    static func orionUUIDString() -> String {
        UUID.version1().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
    }
}
