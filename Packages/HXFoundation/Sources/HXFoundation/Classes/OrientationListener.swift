//
//  OrientationListener.swift
//  VoyagerAppSwift
//
//  Created by Tsvetan Tsvetanov on 5.07.23.
//

import Combine
import UIKit

@MainActor
public final class OrientationListener: ObservableObject {

    private let landscapeOrienations: [UIDeviceOrientation] = [.landscapeLeft, .landscapeRight]
    private let portraitOrientatios: [UIDeviceOrientation] = [.portrait, .portraitUpsideDown]

    @Published public private(set) var currentOrientation: DeviceOrientation

    private var orientationCancellable: AnyCancellable?

    public init() {
        currentOrientation = landscapeOrienations.contains(UIDevice.current.orientation) ? .landscape : .portrait
        bind()
    }

    private func bind() {
        orientationCancellable = NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)
            .sink { [weak self] _ in
                self?.setOrientation(for: UIDevice.current.orientation)
            }
    }

    private func setOrientation(for uiOrientation: UIDeviceOrientation) {
        if landscapeOrienations.contains(uiOrientation) {
            currentOrientation = .landscape
        } else if portraitOrientatios.contains(uiOrientation) {
            currentOrientation = .portrait
        }
    }
}
