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

    @Test("orderedSegments는 시작 시각 순서로, 같은 시각이면 선언 순서로 펼친다")
    func orderedSegmentsFollowStartThenDeclaration() throws {
        let timeline = Timeline {
            parallel {
                Pulse(target: TargetID("third")) { motion(duration: 0.2, delay: 0.1) }
                Pulse(target: TargetID("first")) { motion(duration: 0.2) }
                Pulse(target: TargetID("second")) { motion(duration: 0.2) }
            }
        }

        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: timeline))
        let ordered = plan.orderedSegments

        #expect(ordered.map(\.target) == [TargetID("first"), TargetID("second"), TargetID("third")])
        #expect(ordered.map(\.segment.declarationIndex) == [1, 2, 0])
    }

    @Test("MotionPlan 컴파일은 같은 Target의 겹치는 Motion을 거절한다")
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
