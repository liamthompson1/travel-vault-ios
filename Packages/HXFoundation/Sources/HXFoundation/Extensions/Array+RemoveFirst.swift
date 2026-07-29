//
//  Array+RemoveFirst.swift
//  VoyagerAppSwift
//
//  Created by Filippo Minelle on 08/11/2023.
//

import Foundation

public extension Array {

    /// Removes the first element satisfying a condition, returning it or nil if none is found.
    /// - Parameter condition: condition to find the first `Element` in the array
    /// - Returns: The `Element` that satisfy the condition
    mutating func removeFirst(where condition: (Element) -> Bool) -> Element? {
        guard let index = firstIndex(where: condition) else {
            return nil
        }
        return remove(at: index)
    }
}
