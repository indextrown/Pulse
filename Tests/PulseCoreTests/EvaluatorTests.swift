import Foundation
import Testing
@testable import PulseCore

struct EvaluatorTests {
    // MARK: - Bezier

    @Test("Bezier 토큰은 101개 x에서 참조 구현과 1e-4 안으로 일치한다", arguments: Easing.Bezier.allCases)
    func bezierMatchesReference(_ token: Easing.Bezier) {
        let points = token.controlPoints
        let curve = CubicBezier(token)

        for step in 0...100 {
            let x = Double(step) / 100
            let expected = referenceBezierY(
                x: x,
                x1: points.x1,
                y1: points.y1,
                x2: points.x2,
                y2: points.y2
            )
            #expect(abs(curve.y(atX: x) - expected) <= 1e-4, "token \(token), x \(x)")
        }
    }

    @Test("Bezier 끝점은 정확히 0과 1이다", arguments: Easing.Bezier.allCases)
    func bezierEndpointsAreExact(_ token: Easing.Bezier) {
        let curve = CubicBezier(token)

        #expect(curve.y(atX: 0) == 0)
        #expect(curve.y(atX: 1) == 1)
    }

    // MARK: - Spring

    @Test("Spring은 0에서 출발해 정착 시간 뒤 1에서 0.001 안에 머문다", arguments: Easing.Spring.allCases)
    func springSettles(_ token: Easing.Spring) {
        let curve = SpringCurve(token, duration: token.defaultDuration)

        #expect(curve.value(at: 0) == 0)
        #expect(curve.settlingTime > 0)

        var time = curve.settlingTime
        while time < curve.settlingTime + 1 {
            #expect(abs(1 - curve.value(at: time)) < 0.001, "token \(token), t \(time)")
            time += 0.001
        }
    }

    @Test("반동이 없는 Spring은 끝값을 넘지 않는다")
    func criticallyDampedSpringDoesNotOvershoot() {
        let curve = SpringCurve(.basic, duration: Easing.Spring.basic.defaultDuration)
        var previous = 0.0

        for step in 0...2_000 {
            let value = curve.value(at: Double(step) / 1_000)
            #expect(value <= 1)
            #expect(value >= previous)
            previous = value
        }
    }

    // MARK: - sample

    @Test("t가 nil이거나 첫 Segment 시작 전이면 첫 Segment의 시작값이다")
    func sampleBeforeStartUsesFirstStartValues() throws {
        let target = TargetID("hero")
        let plan = try compile(Pulse(target: target) {
            Motion(
                properties: [.opacity(from: 0, to: 1), .scale(from: 0.8, to: 1)],
                easing: .bezier(.out),
                duration: 0.2,
                delay: 0.1
            )
        })

        #expect(plan.sample(target, at: nil) == MotionValues(opacity: 0, scale: 0.8))
        #expect(plan.sample(target, at: .milliseconds(50)) == MotionValues(opacity: 0, scale: 0.8))
    }

    @Test("Segment 진행 중에는 Easing 곡선으로 보간하고 끝난 뒤에는 끝값을 유지한다")
    func sampleInterpolatesAndHoldsEndValues() throws {
        let target = TargetID("hero")
        let plan = try compile(Pulse(target: target) {
            Motion(
                properties: [.translateY(from: 16, to: 0)],
                easing: .bezier(.ease),
                duration: 0.2
            )
        })

        let middle = plan.sample(target, at: .milliseconds(100))
        let end = plan.sample(target, at: .seconds(1))

        #expect(abs(middle.translateY - 8) < 1e-6)
        #expect(end == MotionValues(translateY: 0))
    }

    @Test("같은 Property는 나중 Segment가 덮고, 아직 시작하지 않은 Segment는 적용하지 않는다")
    func laterSegmentOverridesSameProperty() throws {
        let target = TargetID("hero")
        let plan = try compile(Pulse(target: target) {
            Motion(properties: [.opacity(from: 0, to: 1)], easing: .bezier(.ease), duration: 0.2)
            Motion(
                properties: [.opacity(from: 1, to: 0.5), .translateY(from: 20, to: 0)],
                easing: .bezier(.ease),
                duration: 0.2
            )
        })

        let firstHalf = plan.sample(target, at: .milliseconds(100))
        let secondHalf = plan.sample(target, at: .milliseconds(300))

        #expect(abs(firstHalf.opacity - 0.5) < 1e-6)
        #expect(firstHalf.translateY == 0)
        #expect(abs(secondHalf.opacity - 0.75) < 1e-6)
        #expect(abs(secondHalf.translateY - 10) < 1e-6)
    }

    @Test("반동이 있는 Spring은 할당 구간이 끝난 뒤에도 정착할 때까지 진동한다")
    func springKeepsResidualOscillationAfterLength() throws {
        let target = TargetID("hero")
        let plan = try compile(Pulse(target: target) {
            Motion(properties: [.scale(from: 0, to: 1)], easing: .spring(.large))
        })
        let curve = SpringCurve(.large, duration: Easing.Spring.large.defaultDuration)

        let afterLength = Duration.seconds(Easing.Spring.large.defaultDuration + 0.05)
        let residual = plan.sample(target, at: afterLength).scale

        #expect(plan.settleDuration > plan.duration)
        #expect(abs(residual - curve.value(at: afterLength.timeInterval)) < 1e-9)
        #expect(residual != 1)
        #expect(plan.sample(target, at: plan.settleDuration).scale == 1)
    }

    @Test("Spring 잔여 진동 중에 같은 Property의 다음 Segment가 시작하면 그 시점 값에서 이어받는다")
    func nextSegmentContinuesFromResidualValue() throws {
        let target = TargetID("hero")
        let springLength = Easing.Spring.medium.defaultDuration
        let plan = try compile(Pulse(target: target) {
            Motion(properties: [.scale(from: 0.8, to: 1)], easing: .spring(.medium))
            Motion(properties: [.scale(from: 1, to: 1.2)], easing: .bezier(.out), duration: 0.2)
        })
        let curve = SpringCurve(.medium, duration: springLength)
        let handoff = 0.8 + 0.2 * curve.value(at: springLength)

        let atHandoff = plan.sample(target, at: .seconds(springLength))
        let end = plan.sample(target, at: .seconds(springLength + 0.2))

        #expect(abs(atHandoff.scale - handoff) < 1e-9)
        #expect(atHandoff.scale != 1)
        #expect(abs(end.scale - 1.2) < 1e-9)
    }

    @Test("sample(at:)은 Plan의 모든 Target 값을 돌려준다")
    func sampleAllTargets() throws {
        let title = TargetID("title")
        let card = TargetID("card")
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: Timeline {
            parallel {
                Pulse(target: title) {
                    Motion(properties: [.opacity(from: 0, to: 1)], easing: .bezier(.out), duration: 0.2)
                }
                Pulse(target: card) {
                    Motion(properties: [.scale(from: 0.9, to: 1)], easing: .bezier(.out), duration: 0.2)
                }
            }
        }))

        let values = plan.sample(at: .seconds(1))

        #expect(values == [title: MotionValues(opacity: 1), card: MotionValues(scale: 1)])
    }

    @Test("Bezier만 있는 Plan의 정착 시각은 마지막 Segment 끝이다")
    func bezierOnlySettleDurationEqualsDuration() throws {
        let plan = try compile(Pulse(target: TargetID("hero")) {
            Motion(properties: [.opacity(from: 0, to: 1)], easing: .bezier(.back), duration: 0.3)
        })

        #expect(plan.settleDuration == plan.duration)
    }

    @Test("MotionValues 보간은 0~1 밖의 진행도도 그대로 적용한다")
    func interpolatingAllowsOvershoot() {
        let motion = Motion(
            properties: [.scale(from: 0.5, to: 1), .translateX(from: -10, to: 10)],
            easing: .bezier(.back),
            duration: 0.2
        )

        let values = MotionValues(opacity: 0.3).interpolating(motion, progress: 1.1)

        #expect(values.opacity == 0.3)
        #expect(abs(values.scale - 1.05) < 1e-12)
        #expect(abs(values.translateX - 12) < 1e-12)
    }

    // MARK: - Helpers

    private func compile(_ pulse: Pulse) throws -> MotionPlan {
        try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: pulse))
    }

    /// 이분법만으로 x(s) = x를 1e-12까지 푸는 느리지만 단순한 참조 구현입니다.
    private func referenceBezierY(
        x: Double,
        x1: Double,
        y1: Double,
        x2: Double,
        y2: Double
    ) -> Double {
        func coordinate(_ s: Double, _ p1: Double, _ p2: Double) -> Double {
            let u = 1 - s
            return 3 * u * u * s * p1 + 3 * u * s * s * p2 + s * s * s
        }

        var low = 0.0
        var high = 1.0
        while high - low > 1e-12 {
            let middle = (low + high) / 2
            if coordinate(middle, x1, x2) < x {
                low = middle
            } else {
                high = middle
            }
        }
        return coordinate((low + high) / 2, y1, y2)
    }
}
