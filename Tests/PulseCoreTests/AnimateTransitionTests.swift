import Testing
@testable import PulseCore

struct AnimateTransitionTests {
    @Test("Fade Transition은 투명도를 기본 상태로 바꾼다")
    func fadeResolvesToOpacityMotion() {
        let expected = Motion(
            properties: [.opacity(from: 0, to: 1)],
            easing: .bezier(.out),
            duration: 0.25
        )

        #expect(AnimateTransition.fade.motions == [expected])
    }

    @Test("Scale Transition은 크기와 투명도를 기본 상태로 바꾼다")
    func scaleResolvesToOpacityAndScaleMotion() {
        let expected = Motion(
            properties: [
                .opacity(from: 0, to: 1),
                .scale(from: 0.9, to: 1)
            ],
            easing: .spring(.basic)
        )

        #expect(AnimateTransition.scale.motions == [expected])
    }

    @Test("Slide Transition은 아래에서 기본 위치로 이동한다")
    func slideResolvesToOpacityAndTranslationMotion() {
        let expected = Motion(
            properties: [
                .opacity(from: 0, to: 1),
                .translateY(from: 16, to: 0)
            ],
            easing: .bezier(.out),
            duration: 0.25
        )

        #expect(AnimateTransition.slide.motions == [expected])
    }

    @Test("Motion Builder는 Transition과 Motion의 선언 순서를 보존한다")
    func motionBuilderPreservesTransitionAndMotionOrder() throws {
        let settle = Motion(
            properties: [.scale(from: 1.05, to: 1)],
            easing: .spring(.quick)
        )
        let pulse = Pulse(target: TargetID("hero-card")) {
            AnimateTransition.slide
            settle
        }

        let schedule = try pulse.makeSchedule()

        #expect(pulse.motions == AnimateTransition.slide.motions + [settle])
        #expect(schedule.motions.count == 2)
        #expect(schedule.motions[0].startTime == 0)
        #expect(schedule.motions[0].duration == 0.25)
        #expect(schedule.motions[1].startTime == 0.25)
        #expect(schedule.motions[1].duration == Easing.Spring.quick.defaultDuration)
    }
}
