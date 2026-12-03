//
//  EasingTests.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import Testing
@testable import PulseCore

struct EasingTests {
    
    @Test("Bezier는 정의된 의미 기반 Token만 제공한다")
    func bezierTokensMatchPublicVocabulary() {
        #expect(Easing.Bezier.allCases == [.ease, .out, .expo, .back])
    }
    
    @Test("Spring은 정의된 의미 기반 Token만 제공한다")
    func springTokensMatchPublicVocabulary() {
        #expect(Easing.Spring.allCases == [.quick, .basic, .small, .medium, .large, .slow])
    }

    @Test("Spring은 Token별 기본 재생 시간을 제공한다")
    func springTokensProvideDefaultDurations() {
        #expect(Easing.Spring.quick.defaultDuration == 0.25)
        #expect(Easing.Spring.basic.defaultDuration == 0.50)
        #expect(Easing.Spring.small.defaultDuration == 0.38)
        #expect(Easing.Spring.medium.defaultDuration == 0.35)
        #expect(Easing.Spring.large.defaultDuration == 0.55)
        #expect(Easing.Spring.slow.defaultDuration == 1.10)
    }
}
