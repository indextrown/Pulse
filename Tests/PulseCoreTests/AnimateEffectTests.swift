import Foundation
import Testing
@testable import PulseCore

/// `AnimateEffect`가 기본 상태로 돌아오고, 회전 Property가 다른 Property와 같은 규칙으로 계산되는지 확인합니다.
struct AnimateEffectTests {
    private static let effects: [(String, AnimateEffect)] = [
        ("pulse", .pulse), ("bounce", .bounce), ("wiggle", .wiggle), ("shiver", .shiver), ("float", .float)
    ]

    @Test("모든 Effect는 기본 상태에서 시작해 기본 상태로 끝나고 투명도를 바꾸지 않는다", arguments: effects.map(\.0))
    func effectReturnsToIdentity(name: String) throws {
        let effect = try #require(Self.effects.first { $0.0 == name }?.1)
        var start = MotionValues()
        start.applyStartValues(of: try #require(effect.motions.first))
        var end = MotionValues()
        for motion in effect.motions {
            end.applyEndValues(of: motion)
        }

        #expect(start == MotionValues())
        #expect(end == MotionValues())
        #expect(!effect.motions.flatMap(\.properties).contains { $0.kind == .opacity })
    }

    @Test("모든 Effect는 시간표 검증을 통과하고 재생이 끝나면 기본 상태를 그린다", arguments: effects.map(\.0))
    @MainActor
    func effectCompilesAndSettles(name: String) throws {
        let effect = try #require(Self.effects.first { $0.0 == name }?.1)
        let target = TargetID(name)
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(target: target) { effect }))

        let settled = plan.sample(target, at: plan.settleDuration)

        #expect(abs(settled.scale - 1) < 0.001)
        #expect(abs(settled.translateX) < 0.01)
        #expect(abs(settled.translateY) < 0.01)
        #expect(abs(settled.rotation) < 0.01)
    }

    @Test("회전은 시작값과 끝값 사이를 보간하고 거꾸로 만들 수 있다")
    @MainActor
    func rotationInterpolates() throws {
        let target = TargetID("dial")
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(target: target) {
            Motion(properties: [.rotation(from: 0, to: 90)], easing: .bezier(.out), duration: 0.2)
        }))

        #expect(plan.sample(target, at: nil).rotation == 0)
        #expect(plan.sample(target, at: .seconds(0.2)).rotation == 90)
        #expect(MotionProperty.rotation(from: 0, to: 90).reversed == .rotation(from: 90, to: 0))
        #expect(MotionProperty.rotation(from: 0, to: 90).kind == .rotation)
    }

    @Test("회전 값이 유한하지 않으면 시간표 검증에서 오류가 난다")
    func invalidRotationThrows() {
        let pulse = Pulse(target: TargetID("dial")) {
            Motion(properties: [.rotation(from: 0, to: .infinity)], easing: .bezier(.out), duration: 0.2)
        }

        #expect(throws: PulseScheduleError.invalidPropertyValue(motionIndex: 0, property: .rotation)) {
            try pulse.makeSchedule()
        }
    }

    @Test("Builder에 Effect를 넣으면 Effect의 Motion으로 풀린다")
    func builderAcceptsEffect() {
        let pulse = Pulse(target: TargetID("like")) {
            AnimateEffect.pulse
        }

        #expect(pulse.motions == AnimateEffect.pulse.motions)
    }
}
