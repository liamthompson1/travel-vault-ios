//
//  MultipartFormFileField.swift
//  HXNetworking
//
//  Created by Volodymyr Denysov on 19.03.25.
//

import Foundation

public struct MultipartFormFileField {

    public let data: Data
    public let fieldName: String
    public let fileName: String
    public let mimeType: String

    public init(data: Data, fieldName: String, fileName: String, mimeType: String) {
        self.data = data
        self.fieldName = fieldName
        self.fileName = fileName
        self.mimeType = mimeType
    }
}
