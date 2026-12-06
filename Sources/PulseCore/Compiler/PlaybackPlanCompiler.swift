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

/// 절대 시각에 배치한 Motion 하나와 그 Target입니다.
private struct PlacedSegment {
    let targetID: TargetID
    let segment: MotionPlan.Segment
}

/// 관계 Node 하나를 절대 Offset으로 해석한 중간 결과입니다.
private struct NodeCompilationResult {
    let segments: [PlacedSegment]
    let duration: Duration
    var haptics: [HapticEvent] = []
}

/// 재생 횟수와 방향대로 펼친 Pulse 요소입니다.
private enum ExpandedStep {
    case motion(index: Int, Motion)
    case haptic(Haptic)
}

/// Pulse와 Timeline 선언을 결정론적인 `MotionPlan`으로 변환합니다.
///
/// Compiler는 Target 객체, SwiftUI, 실제 Clock과 Actor 상태를 참조하지 않는 순수 계산입니다.
struct PlaybackPlanCompiler {
    private var nextDeclarationIndex = 0

    static func compile(
        _ snapshot: PlaybackDefinitionSnapshot
    ) throws -> MotionPlan {
        var compiler = Self()
        return try compiler.compile(snapshot)
    }

    private mutating func compile(
        _ snapshot: PlaybackDefinitionSnapshot
    ) throws -> MotionPlan {
        let result: NodeCompilationResult

        var repeatsForever = false
        switch snapshot {
        case .pulse(let pulse):
            result = try compile(pulse, startOffset: .zero, allowsInfinite: true)
            repeatsForever = pulse.playCount == .infinite
        case .timeline(let timeline):
            result = try compile(timeline, startOffset: .zero)
        }

        let sorted = result.segments
            .map { (target: $0.targetID, segment: $0.segment) }
            .sorted { MotionPlan.isOrdered($0.segment, before: $1.segment) }

        try TimelineConflictValidator.validate(sorted)
        var plan = makePlan(from: sorted, repeatsForever: repeatsForever)
        // 같은 시각이면 선언 순서를 지키도록 안정 정렬합니다.
        plan.hapticEvents = result.haptics.enumerated()
            .sorted { $0.element.time == $1.element.time ? $0.offset < $1.offset : $0.element.time < $1.element.time }
            .map(\.element)
        return plan
    }

    private mutating func compile(
        _ node: TimelineDefinitionSnapshot,
        startOffset: Duration
    ) throws -> NodeCompilationResult {
        switch node {
        case .pulse(let pulse):
            try compile(pulse, startOffset: startOffset, allowsInfinite: false)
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

    /// Pulse 하나를 재생 횟수와 방향대로 펼쳐 배치합니다.
    ///
    /// 무한 반복은 한 주기(`alternate`는 정방향 + 역방향 두 번)만 배치하고, 반복은 재생이 맡습니다.
    private mutating func compile(
        _ pulse: PulseDefinitionSnapshot,
        startOffset: Duration,
        allowsInfinite: Bool
    ) throws -> NodeCompilationResult {
        let cycles: Int
        switch pulse.playCount {
        case .times(let count):
            guard count >= 1 else {
                throw PlaybackPlanCompilerError.invalidMotion(targetID: pulse.targetID, error: .invalidPlayCount)
            }
            cycles = count
        case .infinite:
            guard allowsInfinite else {
                throw PlaybackPlanCompilerError.invalidMotion(
                    targetID: pulse.targetID,
                    error: .infinitePlayCountInTimeline
                )
            }
            cycles = pulse.direction == .alternate ? 2 : 1
        }

        // 한 회의 요소: Haptic은 앞 Motion 수(afterMotionCount) 자리에 끼웁니다.
        var forward: [ExpandedStep] = []
        for (index, motion) in pulse.motions.enumerated() {
            forward += pulse.haptics.filter { $0.afterMotionCount == index }.map { .haptic($0.haptic) }
            forward.append(.motion(index: index, motion))
        }
        forward += pulse.haptics.filter { $0.afterMotionCount >= pulse.motions.count }.map { .haptic($0.haptic) }
        let backward: [ExpandedStep] = forward.reversed().map { step in
            if case .motion(let index, let motion) = step {
                return .motion(index: index, motion.reversed)
            }
            return step
        }

        var expanded: [ExpandedStep] = []
        expanded.reserveCapacity(forward.count * cycles)
        for cycle in 0..<cycles {
            let isBackward = switch pulse.direction {
            case .normal: false
            case .reverse: true
            case .alternate: cycle % 2 == 1
            }
            expanded += isBackward ? backward : forward
        }

        var cursor = startOffset
        var segments: [PlacedSegment] = []
        var haptics: [HapticEvent] = []
        segments.reserveCapacity(expanded.count)

        for step in expanded {
            guard case .motion(let motionIndex, let motion) = step else {
                if case .haptic(let haptic) = step {
                    haptics.append(HapticEvent(time: cursor, target: pulse.targetID, haptic: haptic))
                }
                continue
            }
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

            let segment = MotionPlan.Segment(
                start: cursor + validated.delay,
                length: validated.duration,
                motion: motion,
                declarationIndex: nextDeclarationIndex
            )
            segments.append(PlacedSegment(targetID: pulse.targetID, segment: segment))
            nextDeclarationIndex += 1
            cursor = segment.end
        }

        return NodeCompilationResult(
            segments: segments,
            duration: cursor - startOffset,
            haptics: haptics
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
        var segments: [PlacedSegment] = []
        var haptics: [HapticEvent] = []

        for node in nodes {
            let result = try compile(node, startOffset: cursor)
            segments.append(contentsOf: result.segments)
            haptics.append(contentsOf: result.haptics)
            cursor += result.duration
        }

        return NodeCompilationResult(
            segments: segments,
            duration: cursor - startOffset,
            haptics: haptics
        )
    }

    private mutating func compileParallel(
        _ nodes: [TimelineDefinitionSnapshot],
        startOffset: Duration
    ) throws -> NodeCompilationResult {
        guard !nodes.isEmpty else {
            throw PlaybackPlanCompilerError.emptyGroup(.parallel)
        }

        var segments: [PlacedSegment] = []
        var haptics: [HapticEvent] = []
        var duration = Duration.zero

        for node in nodes {
            let result = try compile(node, startOffset: startOffset)
            segments.append(contentsOf: result.segments)
            haptics.append(contentsOf: result.haptics)
            duration = max(duration, result.duration)
        }

        return NodeCompilationResult(segments: segments, duration: duration, haptics: haptics)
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
        var segments: [PlacedSegment] = []
        var haptics: [HapticEvent] = []
        var duration = Duration.zero

        for (index, node) in nodes.enumerated() {
            let offset = intervalDuration * index
            let result = try compile(
                node,
                startOffset: startOffset + offset
            )
            segments.append(contentsOf: result.segments)
            haptics.append(contentsOf: result.haptics)
            duration = max(duration, offset + result.duration)
        }

        return NodeCompilationResult(segments: segments, duration: duration, haptics: haptics)
    }

    private func makePlan(
        from sorted: [(target: TargetID, segment: MotionPlan.Segment)],
        repeatsForever: Bool
    ) -> MotionPlan {
        var tracks: [TargetID: [MotionPlan.Segment]] = [:]
        var duration = Duration.zero

        for (target, segment) in sorted {
            tracks[target, default: []].append(segment)
            duration = max(duration, segment.end)
        }

        // 반복할 길이가 없는 재생(Haptic만 있는 Pulse)은 무한 반복이어도 한 번 울리고 끝냅니다.
        return MotionPlan(tracks: tracks, duration: duration, repeatsForever: repeatsForever && duration > .zero)
    }
}
