import Foundation
import Testing
@testable import PulseCore

struct TimelineConflictValidatorTests {
    @Test("같은 Target의 겹치는 Motion은 선언 위치를 보존해 거절한다")
    func overlappingMotionsAreRejected() {
        let segments = [
            segment(
                target: "hero",
                declarationIndex: 4,
                start: 0,
                duration: 0.4
            ),
            segment(
                target: "hero",
                declarationIndex: 1,
                start: 0.2,
                duration: 0.3
            ),
        ]

        #expect(throws: PlaybackPlanCompilerError.conflictingMotions(
            targetID: TargetID("hero"),
            firstDeclarationIndex: 1,
            secondDeclarationIndex: 4
        )) {
            try TimelineConflictValidator.validate(segments)
        }
    }

    @Test("같은 Target의 맞닿은 Motion은 허용한다")
    func touchingMotionsAreAllowed() throws {
        let segments = [
            segment(
                target: "hero",
                declarationIndex: 0,
                start: 0,
                duration: 0.2
            ),
            segment(
                target: "hero",
                declarationIndex: 1,
                start: 0.2,
                duration: 0.3
            ),
        ]

        try TimelineConflictValidator.validate(segments)
    }

    @Test("충돌 검사는 10000개 Segment를 한 번 순회한다")
    func validationWorkGrowsLinearly() throws {
        let motionCount = 10_000
        let segments = (0..<motionCount).map { index in
            segment(
                target: "hero",
                declarationIndex: index,
                start: Double(index),
                duration: 1
            )
        }
        var metrics = TimelineConflictValidationMetrics()

        try TimelineConflictValidator.validate(
            segments,
            metrics: &metrics
        )

        #expect(metrics.inspectedMotionCount == motionCount)
        #expect(metrics.predecessorComparisonCount == motionCount - 1)
    }

    private func segment(
        target: String,
        declarationIndex: Int,
        start: Double,
        duration: Double
    ) -> (target: TargetID, segment: MotionPlan.Segment) {
        let motion = Motion(
            properties: [.opacity(from: 0, to: 1)],
            easing: .bezier(.ease),
            duration: duration
        )

        return (
            target: TargetID(target),
            segment: MotionPlan.Segment(
                start: Duration(validatedTimeInterval: start),
                length: Duration(validatedTimeInterval: duration),
                motion: motion,
                declarationIndex: declarationIndex
            )
        )
    }
}
