//
//  File.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI

public extension Easing {
    var swiftUIAnimation: Animation {
        switch self {
        case .bezier(.ease):
            .timingCurve(0.25, 0.1, 0.25, 1, duration: 0.35)

        case .bezier(.out):
            .timingCurve(0, 0, 0.2, 1, duration: 0.30)

        case .bezier(.expo):
            .timingCurve(0.16, 1, 0.3, 1, duration: 0.35)

        case .bezier(.back):
            .timingCurve(0.34, 1.56, 0.64, 1, duration: 0.45)

        case .spring(.quick):
            .spring(duration: 0.28, bounce: 0.10)

        case .spring(.basic):
            .spring(duration: 0.40, bounce: 0.12)

        case .spring(.medium):
            .spring(duration: 0.50, bounce: 0.15)

        case .spring(.large):
            .spring(duration: 0.60, bounce: 0.18)

        case .spring(.slow):
            .spring(duration: 0.80, bounce: 0.20)
        }
    }
}
