//
//  File.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI

public extension Easing {
    /// Easing Token을 SwiftUI Animation으로 변환합니다.
    ///
    /// Bezier Easing은 자체 재생 시간을 갖지 않으므로 `duration`을 반드시 전달해야 합니다.
    /// Spring Easing은 `duration`이 없으면 Token의 기본 재생 시간을 사용합니다.
    ///
    /// - Parameter duration: Animation의 재생 시간입니다.
    /// - Returns: Token의 속도와 반동을 반영한 SwiftUI Animation입니다.
    /// - Precondition: Bezier Easing에는 `duration`이 필요합니다.
    func swiftUIAnimation(duration: TimeInterval? = nil) -> Animation {
        switch self {
        case .bezier(let bezier):
            guard let duration else {
                preconditionFailure("Bezier Easing requires an explicit duration.")
            }

            let points = bezier.controlPoints
            return .timingCurve(points.x1, points.y1, points.x2, points.y2, duration: duration)

        case .spring(let spring):
            return .spring(
                duration: duration ?? spring.defaultDuration,
                bounce: spring.bounce
            )
        }
    }
}
