/// 충돌 검사가 전체 Motion 수에 선형으로 증가하는지 확인하는 계측 값입니다.
package struct TimelineConflictValidationMetrics: Equatable {
    private(set) var inspectedMotionCount = 0
    private(set) var predecessorComparisonCount = 0

    package mutating func recordInspection() {
        inspectedMotionCount += 1
    }

    package mutating func recordPredecessorComparison() {
        predecessorComparisonCount += 1
    }
}

/// 시작 Offset으로 정렬한 Motion을 Target별 직전 구간과 한 번씩 비교합니다.
package enum TimelineConflictValidator {
    package static func validate(_ motions: [CompiledMotion]) throws {
        var metrics = TimelineConflictValidationMetrics()
        try validate(motions, metrics: &metrics)
    }

    package static func validate(
        _ motions: [CompiledMotion],
        metrics: inout TimelineConflictValidationMetrics
    ) throws {
        var lastMotionByTarget: [TargetID: CompiledMotion] = [:]
        lastMotionByTarget.reserveCapacity(motions.count)

        for motion in motions {
            metrics.recordInspection()

            if let previous = lastMotionByTarget[motion.targetID] {
                metrics.recordPredecessorComparison()

                guard motion.startOffset >= previous.endOffset else {
                    throw PlaybackPlanCompilerError.conflictingMotions(
                        targetID: motion.targetID,
                        firstDeclarationIndex: min(
                            previous.declarationIndex,
                            motion.declarationIndex
                        ),
                        secondDeclarationIndex: max(
                            previous.declarationIndex,
                            motion.declarationIndex
                        )
                    )
                }
            }

            lastMotionByTarget[motion.targetID] = motion
        }
    }
}
