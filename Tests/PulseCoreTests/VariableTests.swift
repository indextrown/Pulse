import Testing
@testable import PulseCore

/// Variable을 선언하고 재생할 때 숫자로 바꾸는지 확인합니다.
struct VariableTests {
    private let target = TargetID("badge")

    private var pulse: Pulse {
        Pulse(target: target) {
            Motion(properties: [.scale(from: 1, to: .variable("selectedScale"))], easing: .bezier(.out), duration: 0.2)
            Motion(properties: [.translateY(from: .variable("offset"), to: 0), .opacity(from: 0, to: 1)], easing: .bezier(.ease), duration: 0.2)
        }
    }

    @Test("숫자만 쓴 Property는 Variable 없이 이전과 같은 값이다")
    func constantPropertiesStayEqual() {
        let property = MotionProperty.scale(from: 0.9, to: 1)

        #expect(property == MotionProperty(.scale, from: .constant(0.9), to: .constant(1)))
        #expect(property.variableNames.isEmpty)
        #expect(property.reversed == .scale(from: 1, to: 0.9))
    }

    @Test("Pulse는 Motion에 쓴 Variable 이름을 모은다")
    func collectsVariableNames() {
        #expect(pulse.variableNames == ["selectedScale", "offset"])
        #expect(Timeline { pulse }.variableNames == ["selectedScale", "offset"])
    }

    @Test("값을 넘기지 않은 Variable이 있으면 시간표를 만들 수 없다")
    func unresolvedVariableThrows() {
        #expect(throws: PulseScheduleError.unresolvedVariable(motionIndex: 0, property: .scale, name: "selectedScale")) {
            try pulse.makeSchedule()
        }
        #expect(throws: PulseScheduleError.unresolvedVariable(motionIndex: 1, property: .translateY, name: "offset")) {
            try pulse.resolving(["selectedScale": 1.2]).makeSchedule()
        }
    }

    @Test("resolving은 이름이 있는 Variable만 숫자로 바꾸고 나머지 설정은 유지한다")
    func resolvingReplacesNamedVariables() throws {
        let resolved = pulse.resolving(["selectedScale": 1.2, "offset": 24, "unused": 3])

        #expect(resolved.variableNames.isEmpty)
        #expect(resolved.motions[0].properties == [.scale(from: 1, to: 1.2)])
        #expect(resolved.motions[1].properties == [.translateY(from: 24, to: 0), .opacity(from: 0, to: 1)])
        #expect(resolved.target == pulse.target)
        _ = try resolved.makeSchedule()
    }

    @Test("Variable 값을 넘긴 Plan은 그 값으로 샘플링한다")
    func resolvedPlanSamplesValues() throws {
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: pulse.resolving(["selectedScale": 1.5, "offset": 30])))

        #expect(plan.sample(target, at: .milliseconds(200)).scale == 1.5)
        #expect(plan.sample(target, at: .milliseconds(200)).translateY == 30)
        #expect(plan.sample(target, at: .milliseconds(400)).translateY == 0)
    }

    @Test("Timeline.resolving은 중첩된 모든 Pulse에 값을 넘긴다")
    func timelineResolvesNestedPulses() {
        let other = Pulse(target: TargetID("title")) {
            Motion(properties: [.rotation(from: 0, to: .variable("angle"))], easing: .bezier(.ease), duration: 0.1)
        }
        let timeline = Timeline {
            serial {
                pulse
                stagger(interval: 0.1) { other }
            }
        }

        let resolved = timeline.resolving(["selectedScale": 1, "offset": 0, "angle": 12])

        #expect(timeline.variableNames == ["selectedScale", "offset", "angle"])
        #expect(resolved.variableNames.isEmpty)
    }
}
