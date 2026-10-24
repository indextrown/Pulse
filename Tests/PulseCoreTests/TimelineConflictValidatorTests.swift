import Foundation
import Testing
@testable import PulseCore

struct TimelineConflictValidatorTests {
    @Test("같은 Target의 겹치는 Motion은 선언 위치를 보존해 거절한다")
    func overlappingMotionsAreRejected() {
        let motions = [
            compiledMotion(
                target: "hero",
                declarationIndex: 4,
                start: 0,
                duration: 0.4
            ),
            compiledMotion(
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
            try TimelineConflictValidator.validate(motions)
        }
    }

    @Test("같은 Target의 맞닿은 Motion은 허용한다")
    func touchingMotionsAreAllowed() throws {
        let motions = [
            compiledMotion(
                target: "hero",
                declarationIndex: 0,
                start: 0,
                duration: 0.2
            ),
            compiledMotion(
                target: "hero",
                declarationIndex: 1,
                start: 0.2,
                duration: 0.3
            ),
        ]

        try TimelineConflictValidator.validate(motions)
    }

    @Test("충돌 검사는 10000개 Motion을 한 번 순회한다")
    func validationWorkGrowsLinearly() throws {
        let motionCount = 10_000
        let motions = (0..<motionCount).map { index in
            compiledMotion(
                target: "hero",
                declarationIndex: index,
                start: Double(index),
                duration: 1
            )
        }
        var metrics = TimelineConflictValidationMetrics()

        try TimelineConflictValidator.validate(
            motions,
            metrics: &metrics
        )

        #expect(metrics.inspectedMotionCount == motionCount)
        #expect(metrics.predecessorComparisonCount == motionCount - 1)
    }

    private func compiledMotion(
        target: String,
        declarationIndex: Int,
        start: Double,
        duration: Double
    ) -> CompiledMotion {
        let startOffset = Duration(validatedTimeInterval: start)
        let motionDuration = Duration(validatedTimeInterval: duration)
        let motion = Motion(
            properties: [.opacity(from: 0, to: 1)],
            easing: .bezier(.ease),
            duration: duration
        )

        return CompiledMotion(
            targetID: TargetID(target),
            declarationIndex: declarationIndex,
            motionIndex: 0,
            startOffset: startOffset,
            duration: motionDuration,
            endOffset: startOffset + motionDuration,
            motion: motion
        )
    }
}
