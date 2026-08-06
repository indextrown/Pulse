//
//  EasingTests.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import Testing
@testable import Pulse

struct EasingTests {
    
    @Test("Bezier는 정의된 의미 기반 Token만 제공한다")
    func bezierTokensMatchPublicVocabulary() {
        #expect(Easing.Bezier.allCases == [.ease, .out, .expo, .back])
    }
    
    @Test("Spring은 정의된 의미 기반 Token만 제공한다")
    func springTokensMatchPublicVocabulary() {
        #expect(Easing.Spring.allCases == [.quick, .basic, .medium, .large, .slow])
    }
}
