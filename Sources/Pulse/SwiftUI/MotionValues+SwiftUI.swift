//
//  MotionValues+SwiftUI.swift
//  Pulse
//
//  Created by 김동현 on 8/8/26.
//

import SwiftUI

extension View {
    /// Pulse가 계산한 MotionValues를 SwiftUI View의 투명도, 배율, 회전, 위치에 적용합니다.
    func motionValues(_ values: MotionValues) -> some View {
        opacity(values.opacity)
            .scaleEffect(values.scale)
            .rotationEffect(.degrees(values.rotation))
            .offset(x: values.translateX, y: values.translateY)
    }
}
