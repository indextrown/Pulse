//
//  File.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI

public extension Easing {
    func swiftUIAnimation(duration: TimeInterval) -> Animation {
        switch self {
        case .bezier(.ease):
            .timingCurve(0.25, 0.1, 0.25, 1, duration: duration)

        case .bezier(.out):
            .timingCurve(0, 0, 0.2, 1, duration: duration)

        case .bezier(.expo):
            .timingCurve(0.16, 1, 0.3, 1, duration: duration)

        case .bezier(.back):
            .timingCurve(0.34, 1.56, 0.64, 1, duration: duration)

        case .spring(.quick):
            .spring(duration: duration, bounce: 0.10)

        case .spring(.basic):
            .spring(duration: duration, bounce: 0.12)

        case .spring(.medium):
            .spring(duration: duration, bounce: 0.15)

        case .spring(.large):
            .spring(duration: duration, bounce: 0.18)

        case .spring(.slow):
            .spring(duration: duration, bounce: 0.20)
        }
    }
}
