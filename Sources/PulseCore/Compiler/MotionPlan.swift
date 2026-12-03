import Foundation

/// Core v3 Evaluator와 Playback이 읽는 Target 중심의 불변 시간표입니다.
///
/// `CompiledPlaybackPlan`이 Scheduler를 위해 같은 Offset의 Motion을 Batch로 묶는다면,
/// `MotionPlan`은 Target마다 시간순 Segment를 보관해 임의의 시각 t의 값을 계산할 수
/// 있게 합니다. 기존 Runtime이 사라지는 P5까지 두 표현을 함께 만듭니다.
package struct MotionPlan: Sendable, Equatable {
    /// 하나의 Motion을 절대 시작 시각에 배치한 구간입니다.
    package struct Segment: Sendable, Equatable {
        /// Plan 시작부터 이 Motion이 시작하기까지의 시간입니다. Delay가 포함됩니다.
        package let start: Duration

        /// Delay를 제외한 Motion 재생 시간입니다.
        package let length: Duration

        package let motion: Motion

        /// 같은 시작 시각의 Segment를 선언 순서로 정렬하는 키입니다.
        package let declarationIndex: Int

        package var end: Duration {
            start + length
        }
    }

    /// Target별 Segment입니다. 시작 시각 오름차순이며 같은 Target의 구간은 겹치지 않습니다.
    package let tracks: [TargetID: [Segment]]

    /// 마지막 Segment가 끝나는 시각입니다.
    package let duration: Duration

    package var targetIDs: Set<TargetID> {
        Set(tracks.keys)
    }

    package init(tracks: [TargetID: [Segment]], duration: Duration) {
        self.tracks = tracks
        self.duration = duration
    }

    /// Compiler가 검증과 정렬을 마친 실행 계획에서 Target 중심 표현을 만듭니다.
    package init(_ compiledPlan: CompiledPlaybackPlan) {
        self.tracks = compiledPlan.tracks.mapValues { track in
            track.motions.map { compiledMotion in
                Segment(
                    start: compiledMotion.startOffset,
                    length: compiledMotion.duration,
                    motion: compiledMotion.motion,
                    declarationIndex: compiledMotion.declarationIndex
                )
            }
        }
        self.duration = compiledPlan.totalDuration
    }

    /// Pulse 또는 Timeline 선언을 검증하고 `MotionPlan`으로 컴파일합니다.
    package static func compile(
        _ definition: PlaybackDefinitionSnapshot
    ) throws -> MotionPlan {
        MotionPlan(try PlaybackPlanCompiler.compile(definition))
    }
}
