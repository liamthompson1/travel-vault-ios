//
//  VersionTests.swift
//
//
//  Created by Liiban Mukhtar on 30/11/2023.
//

@testable import HXFoundation
import XCTest

final class VersionTests: XCTestCase {

    func test_versionInitialization_withIncompleteVersionString_shouldBeNil() {
        let incompleteVersion = Version("1.2")
        XCTAssertNil(incompleteVersion, "Init should fail for a version string with less than three components")
    }

    func test_compare_withEqualVersions_shouldBeEqual() {
        let version1 = Version(major: 1, minor: 0, patch: 0)
        let version2 = Version("1.0.0")
        XCTAssertEqual(version1.compare(with: version2), .orderedSame)
    }

    func test_compare_withVersionGreater_shouldBeDescending() {
        let version1 = Version(major: 1, minor: 0, patch: 1)
        let version2 = Version("1.0.0")
        XCTAssertEqual(version1.compare(with: version2), .orderedDescending)
    }

    func test_compare_withVersionLess_shouldBeAscending() {
        let version1 = Version(major: 1, minor: 0, patch: 0)
        let version2 = Version("1.1.0")
        XCTAssertEqual(version1.compare(with: version2), .orderedAscending)
    }

    func test_compare_withInvalidVersion_shouldReturnNil() {
        let version1 = Version(major: 1, minor: 0, patch: 0)
        let version2 = Version("invalid_version")
        XCTAssertNil(version1.compare(with: version2))
    }

    func test_compare_withCustomSeparator_shouldWorkCorrectly() {
        let version1 = Version(major: 1, minor: 0, patch: 0)
        let version2 = Version("1_0_0", separator: "_")
        XCTAssertEqual(version1.compare(with: version2), .orderedSame)
    }
}
