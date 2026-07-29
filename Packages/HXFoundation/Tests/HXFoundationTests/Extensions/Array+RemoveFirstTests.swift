//
//  Array+RemoveFirstTests.swift
//
//
//  Created by Filippo Minelle on 09/11/2023.
//

import XCTest

final class Array_RemoveFirstTests: XCTestCase {

    func test_removeFirst_withStringCondition() {
        var words = ["abcde", "bcde", "cde", "de"]

        let removedElement = words.removeFirst { $0.hasPrefix("b") }

        XCTAssertEqual(words, ["abcde", "cde", "de"])
        XCTAssertEqual(removedElement, "bcde")
    }

    func test_removeFirst_withIntegers() {
        var array = [10, 20, 30, 40, 50]

        let removedElement = array.removeFirst { $0 % 3 == 0 }

        XCTAssertEqual(array, [10, 20, 40, 50])
        XCTAssertEqual(removedElement, 30)
    }

    func test_removeFirst_withEmptyArray() {
        var emptyArray: [Int] = []

        let removedElement = emptyArray.removeFirst { $0 > 5 }

        XCTAssertEqual(emptyArray, [])
    }

    func test_removeFirst_withDuplicateElements() {
        var array = [1, 2, 2, 3, 4]

        let removedElement = array.removeFirst { $0 == 2 }

        XCTAssertEqual(array, [1, 2, 3, 4])
        XCTAssertEqual(removedElement, 2)
    }

    func test_removeFirst_withNegativeNumbers() {
        var array = [-5, -3, 0, 2, 4]

        let removedElement = array.removeFirst { $0 < 0 }

        XCTAssertEqual(array, [-3, 0, 2, 4])
        XCTAssertEqual(removedElement, -5)
    }

    func test_removeFirst_withCustomObject() {
        struct Book {
            let title: String
            let pages: Int
        }

        var array = [
            Book(title: "title-1", pages: 300),
            Book(title: "title-2", pages: 200),
            Book(title: "title-3", pages: 400)
        ]

        let removedElement = array.removeFirst { $0.pages > 250 }

        XCTAssertEqual(array.count, 2)
        XCTAssertEqual(removedElement?.title, "title-1")
    }
}
