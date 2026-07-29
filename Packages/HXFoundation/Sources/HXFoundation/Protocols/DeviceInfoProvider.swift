//
//  DeviceInfoProvider.swift
//  VoyagerAppSwift
//
//  Created by Volodymyr Denysov on 22.08.2023.
//

import Foundation

public protocol DeviceInfoProvider: Sendable {
    func deviceModelIdentifier() -> String
    func fontScale() -> CGFloat
    @MainActor func deviceType() -> String
}
