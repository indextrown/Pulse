import Foundation

/// Target 하나에 Motion 목록을 재생했을 때의 값을 시각으로 꺼내는 값입니다.
///
/// `PulsePlayback`은 그려진 프레임으로 시각을 정하지만, SwiftUI Transition처럼 플랫폼이
/// 시간을 정하는 곳에서는 이 값으로 시각 `t`의 값만 계산합니다. 계산은 `MotionPlan`의
/// `sample(_:at:)` 하나를 씁니다.
package struct MotionTrack: Sendable, Equatable {
    private static let target = TargetID("pulse.track")

    private let plan: MotionPlan?

    /// Motion을 선언 순서대로 이어 붙인 Track을 만듭니다. Motion이 유효하지 않으면 값을 바꾸지 않는 빈 Track입니다.
    package init(motions: [Motion]) {
        plan = try? MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(target: Self.target, motions: motions)))
    }

    /// Motion이 유효해 값을 계산할 수 있는지입니다.
    package var isValid: Bool {
        plan != nil
    }

    /// Spring 잔여 진동까지 포함해 끝 상태에 도달하는 시간(초)입니다.
    package var settleDuration: TimeInterval {
        plan?.settleDuration.timeInterval ?? 0
    }

    /// 시작 후 `time`초의 값입니다.
    ///
    /// `reducingMotion`이 참이면 투명도만 시간대로 바꾸고 배율 · 위치 · 회전은 끝 상태로 고정합니다.
    package func values(at time: TimeInterval, reducingMotion: Bool = false) -> MotionValues {
        guard let plan else {
            return MotionValues()
        }
        let values = plan.sample(Self.target, at: .seconds(max(0, time)))
        guard reducingMotion else {
            return values
        }
        return values.replacingMovement(with: plan.sample(Self.target, at: plan.settleDuration))
    }
}
