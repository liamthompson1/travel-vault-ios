//
//  CharacterSet+encodeURIComponentAllowed.swift
//  HXFoundation
//
//  Created by Adam Cocking on 15/05/2025.
//

import Foundation

public extension CharacterSet {
    /// A character set matching the behavior of JavaScript's `encodeURIComponent` used by the backend javascript services.
    ///
    /// This includes only the characters that `encodeURIComponent` leaves unescaped:
    /// A–Z a–z 0–9 - _ . ! ~ * ' ( )
    static let encodeURIComponentAllowed = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()"
    )

}
