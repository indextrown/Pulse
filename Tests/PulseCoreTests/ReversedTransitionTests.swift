import Testing
@testable import PulseCore

/// `Motion.reversed`와 `AnimateTransition.reversed`가 퇴장 Motion을 만드는지 확인합니다.
struct ReversedTransitionTests {
    @Test("Motion.reversed는 모든 Property의 시작값과 끝값을 바꾸고 나머지는 유지한다")
    func motionReversedSwapsValues() {
        let motion = Motion(
            properties: [.opacity(from: 0, to: 1), .translateY(from: 16, to: 0), .scale(from: 0.9, to: 1), .translateX(from: -4, to: 4)],
            easing: .spring(.basic),
            duration: 0.4,
            delay: 0.1
        )

        let reversed = motion.reversed

        #expect(reversed.properties == [.opacity(from: 1, to: 0), .translateY(from: 0, to: 16), .scale(from: 1, to: 0.9), .translateX(from: 4, to: -4)])
        #expect(reversed.easing == .spring(.basic))
        #expect(reversed.duration == 0.4)
        #expect(reversed.delay == 0.1)
        #expect(reversed.reversed == motion)
    }

    @Test("AnimateTransition.reversed는 Motion 순서를 뒤집고 각 Motion을 거꾸로 만든다")
    func transitionReversedEndsHidden() {
        let reversed = AnimateTransition.slide.reversed

        #expect(reversed.motions == AnimateTransition.slide.motions.reversed().map(\.reversed))

        var values = MotionValues()
        for motion in reversed.motions {
            values.applyEndValues(of: motion)
        }
        #expect(values.opacity == 0)
        #expect(values.translateY == 16)
    }

    @Test("Builder에 reversed Transition을 넣으면 퇴장 Motion으로 풀린다")
    func builderAcceptsReversedTransition() {
        let pulse = Pulse(target: TargetID("card")) {
            AnimateTransition.scale.reversed
        }

        #expect(pulse.motions == [Motion(properties: [.opacity(from: 1, to: 0), .scale(from: 1, to: 0.9)], easing: .spring(.basic))])
    }
}
