import Foundation

/// Timeline 안에서 절대 시각으로 해석된 Motion입니다.
public struct ResolvedTimelineMotion: Sendable, Hashable {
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

    package init(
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
public struct TimelineSchedule: Sendable, Hashable {
    /// 시작 시점이 빠른 순서로 정렬한 Motion 목록입니다.
    ///
    /// 시작 시점이 같으면 Timeline에 먼저 선언한 Motion이 앞에 옵니다.
    public let motions: [ResolvedTimelineMotion]

    /// Timeline 시작부터 마지막 Motion 종료까지의 전체 시간입니다.
    public var totalDuration: TimeInterval {
        motions.map(\.endTime).max() ?? 0
    }

    package init(motions: [ResolvedTimelineMotion]) {
        self.motions = motions
    }
}

/// Timeline 시간표를 만들 수 없는 이유입니다.
public enum TimelineScheduleError: Error, Sendable, Equatable {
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
    package func makeSchedule() throws -> TimelineSchedule {
        let plan = try makeCompiledPlaybackPlan()

        let motions = plan.startBatches.flatMap(\.motions).map {
            ResolvedTimelineMotion(
                target: $0.targetID,
                motion: $0.motion,
                startTime: $0.startOffset.timeInterval,
                duration: $0.duration.timeInterval,
                declarationIndex: $0.declarationIndex
            )
        }

        return TimelineSchedule(motions: motions)
    }

    /// Timeline을 새 Runtime과 Legacy Adapter가 함께 읽는 내부 Plan으로 컴파일합니다.
    package func makeCompiledPlaybackPlan() throws -> CompiledPlaybackPlan {
        do {
            return try PlaybackPlanCompiler.compile(
                PlaybackDefinitionSnapshot(timeline: self)
            )
        } catch let error as PlaybackPlanCompilerError {
            throw error.timelineScheduleError
        }
    }
}

package extension PlaybackPlanCompilerError {
    var timelineScheduleError: TimelineScheduleError {
        switch self {
        case .invalidMotion(let targetID, let error):
            .invalidPulse(target: targetID, error: error)
        case .emptyGroup(let kind):
            .emptyGroup(kind)
        case .invalidStaggerInterval:
            .invalidStaggerInterval
        case .conflictingMotions(
            let targetID,
            let firstDeclarationIndex,
            let secondDeclarationIndex
        ):
            .conflictingMotions(
                target: targetID,
                firstDeclarationIndex: firstDeclarationIndex,
                secondDeclarationIndex: secondDeclarationIndex
            )
        }
    }
}
