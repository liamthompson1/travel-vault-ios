//
//  UUID+Version1.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 10.08.2023.
//

import Foundation

public extension UUID {

    static func version1() -> UUID {
        var uuid: uuid_t = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

        withUnsafeMutablePointer(to: &uuid) {
            $0.withMemoryRebound(to: UInt8.self, capacity: 16) {
                uuid_generate_time($0)
            }
        }

        return UUID(uuid: uuid)
    }
}
