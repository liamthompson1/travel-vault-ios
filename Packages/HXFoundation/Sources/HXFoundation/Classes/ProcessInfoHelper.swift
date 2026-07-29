//
//  ProcessInfoHelper.swift
//  VoyagerAppSwift
//
//  Created by Tsvetan Tsvetanov on 18.07.23.
//

import Foundation

public enum ProcessInfoHelper {

    public static var isUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains("-ui-testing")
    }

    public static var isNetworkSuccessful: Bool {
        ProcessInfo.processInfo.environment["-network-success"] == "1"
    }
}
