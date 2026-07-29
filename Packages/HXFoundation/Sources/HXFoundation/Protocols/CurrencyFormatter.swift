//
//  CurrencyFormatter.swift
//
//
//  Created by Tsvetan Tsvetanov on 20.10.23.
//

import Foundation

public protocol CurrencyFormatter {
    func formatPrice(from price: Int) -> String?
}

public final class CurrencyFormatterImpl: CurrencyFormatter {

    public init() {}

    private var numberFormatter: NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "en_GB")
        return formatter
    }

    public func formatPrice(from price: Int) -> String? {
        let basePrice = Double(price) / 100.0
        return numberFormatter.string(from: basePrice as NSNumber)
    }
}
