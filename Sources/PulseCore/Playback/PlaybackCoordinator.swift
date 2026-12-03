import Foundation

/// Target마다 재생 슬롯 하나를 둡니다. 같은 Target에 새 재생이 오면 최신 요청이 이깁니다.
///
/// 새 재생이 슬롯을 가져가면 이전 재생은 그 Target만 놓습니다(`PulsePlayback.release(_:)`).
/// 이전 재생이 마지막 Target까지 놓으면 cancelled가 되고, 코디네이터가 더는 붙잡지 않아 메모리에서 사라집니다.
@MainActor
package final class PlaybackCoordinator {
    private var owners: [TargetID: PulsePlayback] = [:]

    package init() {}

    /// `plan`을 재생할 `PulsePlayback`을 만들고 Plan의 모든 Target 슬롯을 가져옵니다.
    ///
    /// 원점에 필요한 Target은 지금 마운트된 `mounted` 중 Plan에 있는 것입니다.
    package func start(
        _ plan: MotionPlan,
        mounted: Set<TargetID>,
        rule: OriginRule = OriginRule()
    ) -> PulsePlayback {
        let playback = PulsePlayback(plan: plan, required: mounted, rule: rule)
        for target in plan.targetIDs {
            owners.updateValue(playback, forKey: target)?.release(target)
        }
        return playback
    }

    /// Target 슬롯을 가진 재생입니다. 없으면 `nil`입니다.
    package func owner(of target: TargetID) -> PulsePlayback? {
        owners[target]
    }

    /// Target 슬롯을 비우고 그 재생에서도 Target을 뺍니다. Target이 언마운트될 때 부릅니다.
    package func release(_ target: TargetID) {
        owners.removeValue(forKey: target)?.release(target)
    }

    /// 슬롯을 하나 이상 가진 재생 수입니다.
    package var playbackCount: Int {
        Set(owners.values.map(ObjectIdentifier.init)).count
    }
}
