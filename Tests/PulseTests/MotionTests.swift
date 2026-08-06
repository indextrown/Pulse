//
//  MotionTests.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import Testing
@testable import Pulse

struct MotionTests {
    @Test("Motion은 Property, Easing, 재생 시간을 함께 보존한다")
    func motionPreservesDeclaredDescription() {
        let properties: [MotionProperty] = [
            .opacity(from: 0, to: 1),
            .translateY(from: 16, to: 0)
        ]
        let motion = Motion(
            properties: properties,
            easing: .spring(.quick),
            duration: 0.32,
            delay: 0.08
        )

        #expect(motion.properties == properties)
        #expect(motion.easing == .spring(.quick))
        #expect(motion.duration == 0.32)
        #expect(motion.delay == 0.08)
    }
}
