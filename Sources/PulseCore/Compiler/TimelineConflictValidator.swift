/// 충돌 검사가 전체 Motion 수에 선형으로 증가하는지 확인하는 계측 값입니다.
struct TimelineConflictValidationMetrics: Equatable {
    private(set) var inspectedMotionCount = 0
    private(set) var predecessorComparisonCount = 0

    mutating func recordInspection() {
        inspectedMotionCount += 1
    }

    mutating func recordPredecessorComparison() {
        predecessorComparisonCount += 1
    }
}

/// 시작 시각으로 정렬한 Segment를 Target별 직전 구간과 한 번씩 비교합니다.
enum TimelineConflictValidator {
    static func validate(
        _ segments: [(target: TargetID, segment: MotionPlan.Segment)]
    ) throws {
        var metrics = TimelineConflictValidationMetrics()
        try validate(segments, metrics: &metrics)
    }

    static func validate(
        _ segments: [(target: TargetID, segment: MotionPlan.Segment)],
        metrics: inout TimelineConflictValidationMetrics
    ) throws {
        var lastSegmentByTarget: [TargetID: MotionPlan.Segment] = [:]
        lastSegmentByTarget.reserveCapacity(segments.count)

        for (target, segment) in segments {
            metrics.recordInspection()

            if let previous = lastSegmentByTarget[target] {
                metrics.recordPredecessorComparison()

                guard segment.start >= previous.end else {
                    throw PlaybackPlanCompilerError.conflictingMotions(
                        targetID: target,
                        firstDeclarationIndex: min(
                            previous.declarationIndex,
                            segment.declarationIndex
                        ),
                        secondDeclarationIndex: max(
                            previous.declarationIndex,
                            segment.declarationIndex
                        )
                    )
                }
            }

            lastSegmentByTarget[target] = segment
        }
    }
}
