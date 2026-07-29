//
//  UIDevice+CurrentDevice.swift
//  HXFoundation
//
//  Created by Stefan Andreev on 3.12.24.
//

import UIKit

public extension UIDevice {
    static var isiPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    static var isiPhone: Bool {
        UIDevice.current.userInterfaceIdiom == .phone
    }
}
