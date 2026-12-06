import Foundation

/// Compiler가 만드는 Target 중심의 불변 시간표입니다.
///
/// Target마다 시간순 Segment를 보관해 Evaluator가 임의의 시각 t의 값을 계산하고,
/// 공개 `PulseSchedule` · `TimelineSchedule`도 이 값에서 만듭니다.
package struct MotionPlan: Sendable, Equatable {
    /// 하나의 Motion을 절대 시작 시각에 배치한 구간입니다.
    package struct Segment: Sendable, Equatable {
        /// Plan 시작부터 이 Motion이 시작하기까지의 시간입니다. Delay가 포함됩니다.
        let start: Duration

        /// Delay를 제외한 Motion 재생 시간입니다.
        let length: Duration

        let motion: Motion

        /// 같은 시작 시각의 Segment를 선언 순서로 정렬하는 키입니다.
        let declarationIndex: Int

        /// Spring Segment의 곡선입니다. Bezier면 `nil`입니다.
        ///
        /// 곡선을 만들 때 정착 시간을 구하므로, 프레임마다 다시 만들지 않게 Segment를 만들 때 한 번 저장합니다.
        let springCurve: SpringCurve?

        init(start: Duration, length: Duration, motion: Motion, declarationIndex: Int) {
            self.start = start
            self.length = length
            self.motion = motion
            self.declarationIndex = declarationIndex
            switch motion.easing {
            case .bezier:
                springCurve = nil
            case .spring(let token):
                springCurve = SpringCurve(token, duration: length.timeInterval)
            }
        }

        var end: Duration {
            start + length
        }
    }

    /// Target별 Segment입니다. 시작 시각 오름차순이며 같은 Target의 구간은 겹치지 않습니다.
    let tracks: [TargetID: [Segment]]

    /// 마지막 Segment가 끝나는 시각입니다. 무한 반복이면 한 주기의 길이입니다.
    let duration: Duration

    /// 시각 순서로 정렬한 Haptic입니다. 같은 시각이면 선언 순서입니다.
    var hapticEvents: [HapticEvent] = []

    /// 무한 반복(`PlayCount.infinite`)인지입니다. 참이면 재생은 끝나지 않고 `duration`마다 처음으로 돌아갑니다.
    let repeatsForever: Bool

    /// Spring 잔여 진동까지 포함해 모든 Target이 끝 상태에 도달하는 시각입니다. 항상 `duration` 이상입니다.
    ///
    /// 재생은 프레임마다 이 값으로 끝났는지 보므로, Plan을 만들 때 한 번 계산해 저장합니다.
    let settleDuration: Duration

    /// 이 재생이 쓰는 Target입니다. Motion이 있는 Target과 Haptic을 울리는 Target을 함께 담습니다.
    ///
    /// Haptic만 있는 Target도 재생 슬롯을 갖고 원점 판정에 들어가야 그 자리에서 Haptic이 울립니다.
    package var targetIDs: Set<TargetID> {
        Set(tracks.keys).union(hapticEvents.map(\.target))
    }

    package init(tracks: [TargetID: [Segment]], duration: Duration, repeatsForever: Bool = false) {
        self.tracks = tracks
        self.duration = duration
        self.repeatsForever = repeatsForever
        self.settleDuration = Self.settleDuration(of: tracks, duration: duration)
    }

    /// 모든 Target의 Segment를 시작 시각 순서로, 같은 시각이면 선언 순서로 펼칩니다.
    var orderedSegments: [(target: TargetID, segment: Segment)] {
        tracks
            .flatMap { target, segments in segments.map { (target: target, segment: $0) } }
            .sorted { Self.isOrdered($0.segment, before: $1.segment) }
    }

    /// 시작 시각이 빠른 Segment가, 같으면 먼저 선언한 Segment가 앞입니다.
    static func isOrdered(_ lhs: Segment, before rhs: Segment) -> Bool {
        if lhs.start == rhs.start {
            return lhs.declarationIndex < rhs.declarationIndex
        }
        return lhs.start < rhs.start
    }

    /// Pulse 또는 Timeline 선언을 검증하고 `MotionPlan`으로 컴파일합니다.
    package static func compile(
        _ definition: PlaybackDefinitionSnapshot
    ) throws -> MotionPlan {
        try PlaybackPlanCompiler.compile(definition)
    }
}
