//
//  QueryItemVariables.swift
//  HXFoundation
//

import Foundation

public enum QueryItemVariables {

    private static let variablePrefix = "var_"

    public static func extract(from queryItems: [URLQueryItem]?) -> [String: String] {
        guard let queryItems else { return [:] }

        var variables: [String: String] = [:]
        for item in queryItems where item.name.hasPrefix(variablePrefix) {
            let key = String(item.name.dropFirst(variablePrefix.count))
            if !key.isEmpty, let value = item.value {
                variables[key] = value
            }
        }

        return variables
    }

    public static func merge(_ base: [String: String], with overlay: [String: String]) -> [String: String] {
        guard !overlay.isEmpty else { return base }
        guard !base.isEmpty else { return overlay }
        return base.merging(overlay) { _, new in new }
    }
}
