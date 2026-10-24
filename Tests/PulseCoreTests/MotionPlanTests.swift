import Foundation
import Testing
@testable import PulseCore

struct MotionPlanTests {
    @Test("MotionPlan은 Target별 Segment를 Delay가 포함된 절대 시작 시각으로 보관한다")
    func motionPlanKeepsAbsoluteSegmentsPerTarget() throws {
        let title = TargetID("title")
        let card = TargetID("card")
        let timeline = Timeline {
            serial {
                Pulse(target: title) {
                    motion(duration: 0.2)
                }
                parallel {
                    Pulse(target: card) {
                        motion(duration: 0.3, delay: 0.1)
                        motion(duration: 0.2)
                    }
                }
            }
        }

        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: timeline))
        let titleSegments = try #require(plan.tracks[title])
        let cardSegments = try #require(plan.tracks[card])

        #expect(plan.targetIDs == [title, card])
        #expect(seconds(titleSegments.map(\.start)) == [0])
        #expect(seconds(cardSegments.map(\.start)) == [0.3, 0.6])
        #expect(seconds(cardSegments.map(\.length)) == [0.3, 0.2])
        #expect(seconds(cardSegments.map(\.end)) == [0.6, 0.8])
        #expect(isClose(plan.duration.timeInterval, 0.8))
    }

    @Test("MotionPlan은 기존 실행 계획과 같은 시간표를 표현한다")
    func motionPlanMatchesCompiledPlaybackPlan() throws {
        let pulse = Pulse(target: TargetID("hero")) {
            motion(duration: 0.2, delay: 0.1)
            Motion(
                properties: [.scale(from: 0.9, to: 1)],
                easing: .spring(.basic)
            )
        }
        let snapshot = PlaybackDefinitionSnapshot(pulse: pulse)

        let compiledPlan = try PlaybackPlanCompiler.compile(snapshot)
        let motionPlan = try MotionPlan.compile(snapshot)
        let compiledMotions = try #require(compiledPlan.tracks[pulse.target]).motions
        let segments = try #require(motionPlan.tracks[pulse.target])

        #expect(segments.map(\.start) == compiledMotions.map(\.startOffset))
        #expect(segments.map(\.length) == compiledMotions.map(\.duration))
        #expect(segments.map(\.declarationIndex) == compiledMotions.map(\.declarationIndex))
        #expect(motionPlan.duration == compiledPlan.totalDuration)
    }

    @Test("MotionPlan 컴파일은 기존 Compiler와 같은 오류를 던진다")
    func motionPlanRejectsConflictingMotions() {
        let target = TargetID("hero")
        let timeline = Timeline {
            parallel {
                Pulse(target: target) { motion(duration: 0.2) }
                Pulse(target: target) { motion(duration: 0.2) }
            }
        }

        #expect(throws: PlaybackPlanCompilerError.self) {
            try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: timeline))
        }
    }

    @Test("Pulse 동등성과 Hash는 재생 대상 연결 토큰을 무시한다")
    func pulseEqualityIgnoresBinding() {
        let motions = [motion(duration: 0.2)]
        let unbound = Pulse(target: TargetID("hero"), motions: motions)
        let bound = Pulse(
            target: TargetID("hero"),
            motions: motions,
            binding: PulseTargetBinding()
        )

        #expect(unbound == bound)
        #expect(unbound.hashValue == bound.hashValue)
        #expect(unbound.binding == nil)
        #expect(bound.binding != nil)
    }

    private func motion(duration: TimeInterval, delay: TimeInterval = 0) -> Motion {
        Motion(
            properties: [.opacity(from: 0, to: 1)],
            easing: .bezier(.out),
            duration: duration,
            delay: delay
        )
    }

    private func seconds(_ durations: [Duration]) -> [Double] {
        durations.map { ($0.timeInterval * 1_000_000).rounded() / 1_000_000 }
    }

    private func isClose(_ lhs: Double, _ rhs: Double) -> Bool {
        abs(lhs - rhs) < 0.000_001
    }
}
