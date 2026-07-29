//
//  LanguageProvider.swift
//  VoyagerAppSwift
//
//  Created by Adam Cocking on 02/10/2023.
//

import Foundation

// swiftlint:disable identifier_name

public enum LanguageIdentifier: String, CaseIterable, Sendable {
    case en
    case de
}

// swiftlint:enable  identifier_name

public protocol LanguageProvider: Sendable {
    func currentSupportedLang() -> LanguageIdentifier
}

public final class LanguageManager: LanguageProvider {

    public init() {}

    public func currentSupportedLang() -> LanguageIdentifier {
        let currentLanguage = Locale.current.language.languageCode?.identifier
        let supportedLanguage = LanguageIdentifier.allCases.first(where: { $0.rawValue == currentLanguage })

        return supportedLanguage ?? .en
    }
}
