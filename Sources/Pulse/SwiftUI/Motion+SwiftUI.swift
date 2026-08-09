//
//  Motion+SwiftUI.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI

public extension Motion {
    /// Motion의 Easing과 재생 시간을 SwiftUI Animation으로 변환합니다.
    ///
    /// Spring Motion의 `duration`이 없으면 Easing Token의 기본 재생 시간을 사용합니다.
    var swiftUIAnimation: Animation {
        easing.swiftUIAnimation(duration: duration)
    }
}
