import Testing
@testable import Pulse

struct PulseTests {
    @Test("Pulse는 대상과 선언한 Motion 순서를 보존한다")
    func pulsePreservesTargetAndMotionOrder() {
        let appear = Motion(
            properties: [
                .opacity(from: 0, to: 1),
                .translateY(from: 16, to: 0)
            ],
            easing: .bezier(.ease),
            duration: 0.25
        )
        let settle = Motion(
            properties: [.scale(from: 1.05, to: 1)],
            easing: .spring(.basic)
        )
        let target = TargetID("hero-card")

        let pulse = Pulse(target: target, motions: [appear, settle])

        #expect(pulse.target == target)
        #expect(pulse.motions == [appear, settle])
        #expect(pulse.motions != [settle, appear])
    }
}
