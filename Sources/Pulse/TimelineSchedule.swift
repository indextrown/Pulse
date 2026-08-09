import Foundation

/// Timeline 안에서 절대 시각으로 해석된 Motion입니다.
public struct ResolvedTimelineMotion: Hashable {
    /// Motion을 적용할 대상입니다.
    public let target: TargetID

    /// 원본 Motion 설명입니다.
    public let motion: Motion

    /// Timeline 시작점을 기준으로 한 Motion의 시작 시점입니다.
    public let startTime: TimeInterval

    /// Spring 기본 시간을 반영한 실제 재생 시간입니다.
    public let duration: TimeInterval

    /// Timeline을 깊이 우선으로 순회했을 때의 선언 순서입니다.
    public let declarationIndex: Int

    /// Timeline 시작점을 기준으로 한 Motion의 종료 시점입니다.
    public var endTime: TimeInterval {
        startTime + duration
    }

    init(
        target: TargetID,
        motion: Motion,
        startTime: TimeInterval,
        duration: TimeInterval,
        declarationIndex: Int
    ) {
        self.target = target
        self.motion = motion
        self.startTime = startTime
        self.duration = duration
        self.declarationIndex = declarationIndex
    }
}

/// 여러 Pulse를 하나의 시간축으로 해석한 결과입니다.
public struct TimelineSchedule: Hashable {
    /// 시작 시점이 빠른 순서로 정렬한 Motion 목록입니다.
    ///
    /// 시작 시점이 같으면 Timeline에 먼저 선언한 Motion이 앞에 옵니다.
    public let motions: [ResolvedTimelineMotion]

    /// Timeline 시작부터 마지막 Motion 종료까지의 전체 시간입니다.
    public var totalDuration: TimeInterval {
        motions.map(\.endTime).max() ?? 0
    }

    init(motions: [ResolvedTimelineMotion]) {
        self.motions = motions
    }
}

/// Timeline 시간표를 만들 수 없는 이유입니다.
public enum TimelineScheduleError: Error, Equatable {
    /// 시간 관계 묶음에 실행할 요소가 없습니다.
    case emptyGroup(TimelineGroupKind)

    /// Stagger 간격은 0 이상인 유한한 값이어야 합니다.
    case invalidStaggerInterval

    /// Timeline에 포함된 Pulse가 유효하지 않습니다.
    case invalidPulse(target: TargetID, error: PulseScheduleError)

    /// 같은 Target을 제어하는 두 Motion의 시간 구간이 겹칩니다.
    case conflictingMotions(
        target: TargetID,
        firstDeclarationIndex: Int,
        secondDeclarationIndex: Int
    )
}

public extension Timeline {
    /// 중첩된 시간 관계를 절대 시작·종료 시점으로 해석합니다.
    ///
    /// 같은 Target을 제어하는 두 Motion 구간이 겹치면 시간표를 만들지 않습니다. 한 Motion의
    /// 종료 시점과 다음 Motion의 시작 시점이 같으면 겹치지 않은 연속 실행으로 처리합니다.
    ///
    /// - Returns: 시작 시점과 선언 순서로 정렬한 Timeline 시간표입니다.
    /// - Throws: 빈 묶음, 유효하지 않은 Stagger 간격, Pulse 오류 또는 Target 충돌이 있을 때
    ///   `TimelineScheduleError`를 던집니다.
    func makeSchedule() throws -> TimelineSchedule {
        var resolver = TimelineResolver()
        let result = try resolver.resolve(
            .serial(nodes),
            startTime: 0
        )
        let motions = result.motions.sorted {
            if $0.startTime == $1.startTime {
                return $0.declarationIndex < $1.declarationIndex
            }

            return $0.startTime < $1.startTime
        }

        try validateConflicts(in: motions)

        return TimelineSchedule(motions: motions)
    }

    private func validateConflicts(
        in motions: [ResolvedTimelineMotion]
    ) throws {
        for firstIndex in motions.indices {
            for secondIndex in motions.index(after: firstIndex)..<motions.endIndex {
                let first = motions[firstIndex]
                let second = motions[secondIndex]

                guard first.target == second.target else {
                    continue
                }

                let overlapStart = max(first.startTime, second.startTime)
                let overlapEnd = min(first.endTime, second.endTime)

                guard overlapStart < overlapEnd else {
                    continue
                }

                throw TimelineScheduleError.conflictingMotions(
                    target: first.target,
                    firstDeclarationIndex: min(
                        first.declarationIndex,
                        second.declarationIndex
                    ),
                    secondDeclarationIndex: max(
                        first.declarationIndex,
                        second.declarationIndex
                    )
                )
            }
        }
    }
}

private struct TimelineResolution {
    let motions: [ResolvedTimelineMotion]
    let duration: TimeInterval
}

private struct TimelineResolver {
    private var declarationIndex = 0

    mutating func resolve(
        _ node: TimelineNode,
        startTime: TimeInterval
    ) throws -> TimelineResolution {
        switch node {
        case .pulse(let pulse):
            try resolve(pulse, startTime: startTime)
        case .serial(let nodes):
            try resolveSerial(nodes, startTime: startTime)
        case .parallel(let nodes):
            try resolveParallel(nodes, startTime: startTime)
        case .stagger(let interval, let nodes):
            try resolveStagger(
                nodes,
                interval: interval,
                startTime: startTime
            )
        }
    }

    private mutating func resolve(
        _ pulse: Pulse,
        startTime: TimeInterval
    ) throws -> TimelineResolution {
        let schedule: PulseSchedule

        do {
            schedule = try pulse.makeSchedule()
        } catch let error as PulseScheduleError {
            throw TimelineScheduleError.invalidPulse(
                target: pulse.target,
                error: error
            )
        }

        let motions = schedule.motions.map { resolvedMotion in
            defer { declarationIndex += 1 }

            return ResolvedTimelineMotion(
                target: pulse.target,
                motion: resolvedMotion.motion,
                startTime: startTime + resolvedMotion.startTime,
                duration: resolvedMotion.duration,
                declarationIndex: declarationIndex
            )
        }

        return TimelineResolution(
            motions: motions,
            duration: schedule.totalDuration
        )
    }

    private mutating func resolveSerial(
        _ nodes: [TimelineNode],
        startTime: TimeInterval
    ) throws -> TimelineResolution {
        guard !nodes.isEmpty else {
            throw TimelineScheduleError.emptyGroup(.serial)
        }

        var cursor = startTime
        var motions: [ResolvedTimelineMotion] = []

        for node in nodes {
            let result = try resolve(node, startTime: cursor)
            motions.append(contentsOf: result.motions)
            cursor += result.duration
        }

        return TimelineResolution(
            motions: motions,
            duration: cursor - startTime
        )
    }

    private mutating func resolveParallel(
        _ nodes: [TimelineNode],
        startTime: TimeInterval
    ) throws -> TimelineResolution {
        guard !nodes.isEmpty else {
            throw TimelineScheduleError.emptyGroup(.parallel)
        }

        var motions: [ResolvedTimelineMotion] = []
        var duration: TimeInterval = 0

        for node in nodes {
            let result = try resolve(node, startTime: startTime)
            motions.append(contentsOf: result.motions)
            duration = max(duration, result.duration)
        }

        return TimelineResolution(motions: motions, duration: duration)
    }

    private mutating func resolveStagger(
        _ nodes: [TimelineNode],
        interval: TimeInterval,
        startTime: TimeInterval
    ) throws -> TimelineResolution {
        guard !nodes.isEmpty else {
            throw TimelineScheduleError.emptyGroup(.stagger)
        }

        guard interval.isFinite, interval >= 0 else {
            throw TimelineScheduleError.invalidStaggerInterval
        }

        var motions: [ResolvedTimelineMotion] = []
        var duration: TimeInterval = 0

        for (index, node) in nodes.enumerated() {
            let offset = Double(index) * interval
            let result = try resolve(
                node,
                startTime: startTime + offset
            )
            motions.append(contentsOf: result.motions)
            duration = max(duration, offset + result.duration)
        }

        return TimelineResolution(motions: motions, duration: duration)
    }
}
