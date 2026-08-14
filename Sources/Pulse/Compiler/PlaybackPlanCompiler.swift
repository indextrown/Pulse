import Foundation

/// Playback Plan을 만들 수 없는 내부 실패 이유입니다.
enum PlaybackPlanCompilerError: Error, Equatable {
    case invalidMotion(targetID: TargetID, error: PulseScheduleError)
    case emptyGroup(TimelineGroupKind)
    case invalidStaggerInterval
    case conflictingMotions(
        targetID: TargetID,
        firstDeclarationIndex: Int,
        secondDeclarationIndex: Int
    )
}

/// Compiler 단계가 입력 Motion 수에 맞게 증가하는지 검증하는 내부 계측 값입니다.
///
/// Wall-clock과 달리 실행 환경에 영향을 받지 않으므로 알고리즘 복잡도의 회귀를
/// 결정론적으로 확인할 때 사용합니다.
struct PlaybackPlanCompilationMetrics: Equatable {
    fileprivate(set) var nodeVisitCount = 0
    fileprivate(set) var motionValidationCount = 0
    fileprivate(set) var sortInputCount = 0
    fileprivate(set) var conflictInspectionCount = 0
    fileprivate(set) var conflictComparisonCount = 0
    fileprivate(set) var trackMotionInsertionCount = 0
    fileprivate(set) var batchMotionInsertionCount = 0
    fileprivate(set) var trackCount = 0
    fileprivate(set) var batchCount = 0
}

/// Compiler 계측을 Production 경로에서 제거할 수 있게 만드는 내부 전략입니다.
private protocol PlaybackPlanCompilationInstrumenting {
    mutating func recordNodeVisit()
    mutating func recordMotionValidation()
    mutating func recordSortInput(count: Int)
    mutating func validateConflicts(_ motions: [CompiledMotion]) throws
    mutating func recordTrackMotionInsertion()
    mutating func recordBatchMotionInsertion()
    mutating func recordTrackCreation()
    mutating func recordBatchCreation()
}

/// 일반 Runtime Compile에서 계측 분기와 Counter 쓰기를 만들지 않는 전략입니다.
private struct DisabledPlaybackPlanCompilationInstrumentation:
    PlaybackPlanCompilationInstrumenting
{
    mutating func recordNodeVisit() {}
    mutating func recordMotionValidation() {}
    mutating func recordSortInput(count: Int) {}
    mutating func recordTrackMotionInsertion() {}
    mutating func recordBatchMotionInsertion() {}
    mutating func recordTrackCreation() {}
    mutating func recordBatchCreation() {}

    mutating func validateConflicts(_ motions: [CompiledMotion]) throws {
        try TimelineConflictValidator.validate(motions)
    }
}

/// 테스트와 Benchmark에서 Compiler 단계별 연산 수를 기록하는 전략입니다.
private struct EnabledPlaybackPlanCompilationInstrumentation:
    PlaybackPlanCompilationInstrumenting
{
    private(set) var metrics = PlaybackPlanCompilationMetrics()

    mutating func recordNodeVisit() {
        metrics.nodeVisitCount += 1
    }

    mutating func recordMotionValidation() {
        metrics.motionValidationCount += 1
    }

    mutating func recordSortInput(count: Int) {
        metrics.sortInputCount += count
    }

    mutating func validateConflicts(_ motions: [CompiledMotion]) throws {
        var conflictMetrics = TimelineConflictValidationMetrics()
        defer {
            metrics.conflictInspectionCount += conflictMetrics.inspectedMotionCount
            metrics.conflictComparisonCount += conflictMetrics.predecessorComparisonCount
        }

        try TimelineConflictValidator.validate(
            motions,
            metrics: &conflictMetrics
        )
    }

    mutating func recordTrackMotionInsertion() {
        metrics.trackMotionInsertionCount += 1
    }

    mutating func recordBatchMotionInsertion() {
        metrics.batchMotionInsertionCount += 1
    }

    mutating func recordTrackCreation() {
        metrics.trackCount += 1
    }

    mutating func recordBatchCreation() {
        metrics.batchCount += 1
    }
}

/// 관계 Node 하나를 절대 Offset으로 해석한 중간 결과입니다.
private struct NodeCompilationResult {
    let motions: [CompiledMotion]
    let duration: Duration
}

/// Pulse와 Timeline 선언을 결정론적인 불변 실행 계획으로 변환합니다.
///
/// Compiler는 Target 객체, SwiftUI, 실제 Clock과 Actor 상태를 참조하지 않는 순수 계산입니다.
struct PlaybackPlanCompiler {
    static func compile(
        _ snapshot: PlaybackDefinitionSnapshot
    ) throws -> CompiledPlaybackPlan {
        var compiler = PlaybackPlanCompilerImplementation(
            instrumentation: DisabledPlaybackPlanCompilationInstrumentation()
        )
        return try compiler.compile(snapshot)
    }

    /// Compiler 결과와 단계별 연산 수를 함께 반환합니다.
    ///
    /// Runtime 재생 경로에서는 사용하지 않으며 구조적 성능 테스트와 수동 Benchmark에만
    /// 사용합니다.
    static func compileWithMetrics(
        _ snapshot: PlaybackDefinitionSnapshot
    ) throws -> (
        plan: CompiledPlaybackPlan,
        metrics: PlaybackPlanCompilationMetrics
    ) {
        var compiler = PlaybackPlanCompilerImplementation(
            instrumentation: EnabledPlaybackPlanCompilationInstrumentation()
        )
        let plan = try compiler.compile(snapshot)
        return (plan, compiler.instrumentation.metrics)
    }
}

private struct PlaybackPlanCompilerImplementation<
    Instrumentation: PlaybackPlanCompilationInstrumenting
> {
    private var nextDeclarationIndex = 0
    var instrumentation: Instrumentation

    init(instrumentation: Instrumentation) {
        self.instrumentation = instrumentation
    }

    mutating func compile(
        _ snapshot: PlaybackDefinitionSnapshot
    ) throws -> CompiledPlaybackPlan {
        let result: NodeCompilationResult

        switch snapshot {
        case .pulse(let pulse):
            instrumentation.recordNodeVisit()
            result = try compile(pulse, startOffset: .zero)
        case .timeline(let timeline):
            result = try compile(timeline, startOffset: .zero)
        }

        let sortedMotions = result.motions.sorted { lhs, rhs in
            if lhs.startOffset == rhs.startOffset {
                return lhs.declarationIndex < rhs.declarationIndex
            }

            return lhs.startOffset < rhs.startOffset
        }

        instrumentation.recordSortInput(count: sortedMotions.count)
        try instrumentation.validateConflicts(sortedMotions)
        return makePlan(from: sortedMotions)
    }

    private mutating func compile(
        _ node: TimelineDefinitionSnapshot,
        startOffset: Duration
    ) throws -> NodeCompilationResult {
        instrumentation.recordNodeVisit()

        switch node {
        case .pulse(let pulse):
            return try compile(pulse, startOffset: startOffset)
        case .serial(let nodes):
            return try compileSerial(nodes, startOffset: startOffset)
        case .parallel(let nodes):
            return try compileParallel(nodes, startOffset: startOffset)
        case .stagger(let interval, let nodes):
            return try compileStagger(
                nodes,
                interval: interval,
                startOffset: startOffset
            )
        }
    }

    private mutating func compile(
        _ pulse: PulseDefinitionSnapshot,
        startOffset: Duration
    ) throws -> NodeCompilationResult {
        var cursor = startOffset
        var compiledMotions: [CompiledMotion] = []
        compiledMotions.reserveCapacity(pulse.motions.count)

        for (motionIndex, motion) in pulse.motions.enumerated() {
            instrumentation.recordMotionValidation()
            let validated: ValidatedMotion

            do {
                validated = try MotionValidator.validate(
                    motion,
                    motionIndex: motionIndex
                )
            } catch let error as PulseScheduleError {
                throw PlaybackPlanCompilerError.invalidMotion(
                    targetID: pulse.targetID,
                    error: error
                )
            }

            let motionStartOffset = cursor + validated.delay
            let motionEndOffset = motionStartOffset + validated.duration
            compiledMotions.append(
                CompiledMotion(
                    targetID: pulse.targetID,
                    declarationIndex: nextDeclarationIndex,
                    motionIndex: motionIndex,
                    startOffset: motionStartOffset,
                    duration: validated.duration,
                    endOffset: motionEndOffset,
                    motion: motion
                )
            )
            nextDeclarationIndex += 1
            cursor = motionEndOffset
        }

        return NodeCompilationResult(
            motions: compiledMotions,
            duration: cursor - startOffset
        )
    }

    private mutating func compileSerial(
        _ nodes: [TimelineDefinitionSnapshot],
        startOffset: Duration
    ) throws -> NodeCompilationResult {
        guard !nodes.isEmpty else {
            throw PlaybackPlanCompilerError.emptyGroup(.serial)
        }

        var cursor = startOffset
        var motions: [CompiledMotion] = []

        for node in nodes {
            let result = try compile(node, startOffset: cursor)
            motions.append(contentsOf: result.motions)
            cursor += result.duration
        }

        return NodeCompilationResult(
            motions: motions,
            duration: cursor - startOffset
        )
    }

    private mutating func compileParallel(
        _ nodes: [TimelineDefinitionSnapshot],
        startOffset: Duration
    ) throws -> NodeCompilationResult {
        guard !nodes.isEmpty else {
            throw PlaybackPlanCompilerError.emptyGroup(.parallel)
        }

        var motions: [CompiledMotion] = []
        var duration = Duration.zero

        for node in nodes {
            let result = try compile(node, startOffset: startOffset)
            motions.append(contentsOf: result.motions)
            duration = max(duration, result.duration)
        }

        return NodeCompilationResult(motions: motions, duration: duration)
    }

    private mutating func compileStagger(
        _ nodes: [TimelineDefinitionSnapshot],
        interval: TimeInterval,
        startOffset: Duration
    ) throws -> NodeCompilationResult {
        guard !nodes.isEmpty else {
            throw PlaybackPlanCompilerError.emptyGroup(.stagger)
        }

        guard interval.isFinite, interval >= 0 else {
            throw PlaybackPlanCompilerError.invalidStaggerInterval
        }

        let intervalDuration = Duration(validatedTimeInterval: interval)
        var motions: [CompiledMotion] = []
        var duration = Duration.zero

        for (index, node) in nodes.enumerated() {
            let offset = intervalDuration * index
            let result = try compile(
                node,
                startOffset: startOffset + offset
            )
            motions.append(contentsOf: result.motions)
            duration = max(duration, offset + result.duration)
        }

        return NodeCompilationResult(motions: motions, duration: duration)
    }

    private mutating func makePlan(
        from sortedMotions: [CompiledMotion]
    ) -> CompiledPlaybackPlan {
        var motionsByTarget: [TargetID: [CompiledMotion]] = [:]
        var startBatches: [PlaybackStartBatch] = []
        var currentBatchMotions: [CompiledMotion] = []
        var currentBatchOffset: Duration?
        var totalDuration = Duration.zero

        motionsByTarget.reserveCapacity(sortedMotions.count)

        for motion in sortedMotions {
            motionsByTarget[motion.targetID, default: []].append(motion)
            instrumentation.recordTrackMotionInsertion()
            instrumentation.recordBatchMotionInsertion()
            totalDuration = max(totalDuration, motion.endOffset)

            if currentBatchOffset == motion.startOffset {
                currentBatchMotions.append(motion)
            } else {
                if let currentBatchOffset {
                    startBatches.append(
                        PlaybackStartBatch(
                            offset: currentBatchOffset,
                            motions: currentBatchMotions
                        )
                    )
                    instrumentation.recordBatchCreation()
                }

                currentBatchOffset = motion.startOffset
                currentBatchMotions = [motion]
            }
        }

        if let currentBatchOffset {
            startBatches.append(
                PlaybackStartBatch(
                    offset: currentBatchOffset,
                    motions: currentBatchMotions
                )
            )
            instrumentation.recordBatchCreation()
        }

        var tracks: [TargetID: CompiledTargetTrack] = [:]
        tracks.reserveCapacity(motionsByTarget.count)

        for (targetID, motions) in motionsByTarget {
            guard let firstMotion = motions.first,
                  let lastMotion = motions.last else {
                continue
            }

            tracks[targetID] = CompiledTargetTrack(
                targetID: targetID,
                motions: motions,
                firstMotion: firstMotion,
                endOffset: lastMotion.endOffset
            )
            instrumentation.recordTrackCreation()
        }

        return CompiledPlaybackPlan(
            tracks: tracks,
            startBatches: startBatches,
            targetIDs: Set(tracks.keys),
            totalDuration: totalDuration
        )
    }
}
