import Foundation

/// Playback Plan을 만들 수 없는 내부 실패 이유입니다.
package enum PlaybackPlanCompilerError: Error, Equatable {
    case invalidMotion(targetID: TargetID, error: PulseScheduleError)
    case emptyGroup(TimelineGroupKind)
    case invalidStaggerInterval
    case conflictingMotions(
        targetID: TargetID,
        firstDeclarationIndex: Int,
        secondDeclarationIndex: Int
    )
}

/// 관계 Node 하나를 절대 Offset으로 해석한 중간 결과입니다.
private struct NodeCompilationResult {
    let motions: [CompiledMotion]
    let duration: Duration
}

/// Pulse와 Timeline 선언을 결정론적인 불변 실행 계획으로 변환합니다.
///
/// Compiler는 Target 객체, SwiftUI, 실제 Clock과 Actor 상태를 참조하지 않는 순수 계산입니다.
package struct PlaybackPlanCompiler {
    private var nextDeclarationIndex = 0

    package static func compile(
        _ snapshot: PlaybackDefinitionSnapshot
    ) throws -> CompiledPlaybackPlan {
        var compiler = Self()
        return try compiler.compile(snapshot)
    }

    private mutating func compile(
        _ snapshot: PlaybackDefinitionSnapshot
    ) throws -> CompiledPlaybackPlan {
        let result: NodeCompilationResult

        switch snapshot {
        case .pulse(let pulse):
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

        try TimelineConflictValidator.validate(sortedMotions)
        return makePlan(from: sortedMotions)
    }

    private mutating func compile(
        _ node: TimelineDefinitionSnapshot,
        startOffset: Duration
    ) throws -> NodeCompilationResult {
        switch node {
        case .pulse(let pulse):
            try compile(pulse, startOffset: startOffset)
        case .serial(let nodes):
            try compileSerial(nodes, startOffset: startOffset)
        case .parallel(let nodes):
            try compileParallel(nodes, startOffset: startOffset)
        case .stagger(let interval, let nodes):
            try compileStagger(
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

    private func makePlan(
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
        }

        return CompiledPlaybackPlan(
            tracks: tracks,
            startBatches: startBatches,
            targetIDs: Set(tracks.keys),
            totalDuration: totalDuration
        )
    }
}
