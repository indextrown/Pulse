//
//  MotionTests.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import Testing
@testable import PulseCore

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

    @Test("MotionValues는 시작값과 끝값만 바꾸고 없는 Property는 유지한다")
    func motionValuesApplyStartAndEndValues() {
        let motion = Motion(
            properties: [
                .opacity(from: 0, to: 1),
                .scale(from: 0.9, to: 1),
                .translateY(from: 16, to: 0)
            ],
            easing: .spring(.basic)
        )
        var values = MotionValues(
            opacity: 0.5,
            scale: 0.8,
            translateX: 12,
            translateY: -4
        )

        values.applyStartValues(of: motion)

        #expect(values.opacity == 0)
        #expect(values.scale == 0.9)
        #expect(values.translateX == 12)
        #expect(values.translateY == 16)

        values.applyEndValues(of: motion)

        #expect(values.opacity == 1)
        #expect(values.scale == 1)
        #expect(values.translateX == 12)
        #expect(values.translateY == 0)
    }
}
