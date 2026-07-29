//
//  OrionEventPageInfoProvider.swift
//  Orion
//
//  Created by Adam Cocking on 19/08/2025.
//

public protocol OrionEventPageInfoProvider: AnyObject, Sendable {
    func pageInfo() async -> OrionEventPageInfo?
}
