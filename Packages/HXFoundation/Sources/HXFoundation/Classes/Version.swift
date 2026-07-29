//
//  Version.swift
//  VoyagerAppSwift
//
//  Created by Liiban Mukhtar on 30/11/2023.
//

import Foundation

public struct Version {

    // MARK: - Properties

    let major: Int
    let minor: Int
    let patch: Int

    // MARK: - Init

    init(
        major: Int,
        minor: Int,
        patch: Int
    ) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    public init?(
        _ versionString: String,
        separator: String = "."
    ) {
        let components = versionString.components(separatedBy: separator)
        guard components.count == 3,
              let major = Int(components[0]),
              let minor = Int(components[1]),
              let patch = Int(components[2]) else {
            return nil
        }
        self.init(major: major, minor: minor, patch: patch)
    }
}

extension Version {
    private var components: [String] {
        [
            String(major),
            String(minor),
            String(patch)
        ]
    }

    public func compare(with version: Version?) -> ComparisonResult? {
        guard let version else {
            return nil
        }

        return components
            .joined(separator: ".")
            .compare(
                version.components.joined(separator: "."),
                options: .numeric
            )
    }
}
