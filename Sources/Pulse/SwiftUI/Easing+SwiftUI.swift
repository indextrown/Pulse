//
//  File.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI

public extension Easing {
    func swiftUIAnimation(duration: TimeInterval? = nil) -> Animation {
        switch self {
        case .bezier(let bezier):
            guard let duration else {
                preconditionFailure("Bezier Easing requires an explicit duration.")
            }

            switch bezier {
            case .ease:
                return .timingCurve(0.42, 0, 0.58, 1, duration: duration)

            case .out:
                return .timingCurve(0, 0, 0.58, 1, duration: duration)

            case .expo:
                return .timingCurve(0.16, 1, 0.3, 1, duration: duration)

            case .back:
                return .timingCurve(0.34, 1.56, 0.64, 1, duration: duration)
            }

        case .spring(let spring):
            return .spring(
                duration: duration ?? spring.defaultDuration,
                bounce: spring.swiftUIBounce
            )
        }
    }
}

private extension Easing.Spring {
    var swiftUIBounce: Double {
        switch self {
        case .quick:
            0
        case .basic:
            0
        case .small:
            0
        case .medium:
            0.12
        case .large:
            0.18
        case .slow:
            0
        }
    }
}
