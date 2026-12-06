import Foundation
import Observation

/// SwiftUI Target 하나의 식별자와 마지막으로 그린 값을 보관합니다.
///
/// 재생은 들지 않습니다. 프레임마다 `PlaybackCoordinator`에 이 Target 슬롯의 소유 재생을 묻고,
/// 소유 재생이 없으면 마지막으로 그린 값(restingValues)을 그립니다.
@MainActor
@Observable
final class SwiftUITargetStore {
    let id: TargetID

    /// `TimelineView`가 프레임을 받아야 하는지입니다. SwiftUI가 관찰하는 값은 이것 하나입니다.
    ///
    /// body 안에서는 바꾸지 않습니다. 재생 시작 · 취소 · 마운트 때와, 상태 변화를 다음
    /// 런루프로 미룬 뒤에만 바꿉니다.
    private(set) var isFrameDriving = false

    /// 울릴 Haptic 요청입니다. `.pulseTarget`이 `sensoryFeedback`의 trigger로 관찰합니다.
    private(set) var hapticRequest = HapticRequest()

    /// 마지막으로 그린 값입니다. 소유 재생이 없을 때 이 값을 그립니다.
    ///
    /// body에서 매 프레임 기록하므로 관찰하지 않습니다.
    @ObservationIgnored
    private(set) var values: MotionValues

    /// 이 Store를 그리는 `.pulseTarget` 수입니다.
    @ObservationIgnored
    var mountCount = 0

    init(id: TargetID, values: MotionValues) {
        self.id = id
        self.values = values
    }

    /// 프레임 시각 `date`에 그릴 값을 계산하고 기록합니다. `TimelineView` body에서 부릅니다.
    func draw(owner: PulsePlayback?, at date: Date, reducingMotion: Bool = false) -> MotionValues {
        guard let owner else {
            return values
        }

        let timestamp = Duration.seconds(date.timeIntervalSinceReferenceDate)
        // Haptic만 있는 재생도 프레임을 넘겨 원점을 잡지만, 그릴 Motion이 없으니 지금 값을 그대로 둡니다.
        let sampled = owner.values(for: id, frame: timestamp, reducingMotion: reducingMotion)
        if owner.hasMotion(for: id) {
            values = sampled
        }
        return values
    }

    /// Haptic을 울리도록 요청합니다. body 밖에서만 부릅니다.
    func requestHaptic(_ haptic: Haptic) {
        hapticRequest = HapticRequest(count: hapticRequest.count + 1, haptic: haptic)
    }

    /// 소유 재생의 상태에 맞춰 프레임 공급 여부를 갱신합니다. body 밖에서만 부릅니다.
    func refresh(owner: PulsePlayback?) {
        let isFrameDriving = owner?.isFrameDriving ?? false
        if self.isFrameDriving != isFrameDriving {
            self.isFrameDriving = isFrameDriving
        }
    }
}

/// `sensoryFeedback(trigger:)`에 넘기는 Haptic 요청입니다. 같은 Haptic도 요청할 때마다 `count`가 달라집니다.
struct HapticRequest: Equatable {
    var count = 0
    var haptic: Haptic?
}
