/// Motion의 시간축에 맞춰 울리는 촉각 피드백입니다.
///
/// Haptic은 값이 바뀌는 Property가 아니라 시간표 위의 사건입니다. `Pulse`의 Motion Builder 안에
/// Motion과 함께 선언하면, 선언한 자리에서 울립니다. 앞 Motion이 끝나는 시각이고, 맨 앞에 두면
/// 재생이 시작될 때입니다.
///
/// ```swift
/// Pulse(target: likeTarget) {
///     Haptic.impact(.light)
///     AnimateEffect.bounce
///     Haptic.success
/// }
/// ```
///
/// 플랫폼 Adapter가 실제 피드백으로 바꿉니다. 촉각 피드백 장치가 없는 기기에서는 울리지 않습니다.
public enum Haptic: Sendable, Hashable {
    /// 선택이 바뀔 때의 가벼운 피드백입니다.
    case selection

    /// 작업이 성공했을 때의 피드백입니다.
    case success

    /// 주의가 필요할 때의 피드백입니다.
    case warning

    /// 작업이 실패했을 때의 피드백입니다.
    case error

    /// 물체가 부딪히는 느낌의 피드백입니다.
    case impact(ImpactWeight)

    /// 충돌 피드백의 세기입니다.
    public enum ImpactWeight: Sendable, Hashable {
        case light
        case medium
        case heavy
    }
}

/// Pulse 안에서 Haptic이 울리는 자리입니다.
public struct PulseHaptic: Sendable, Hashable {
    /// 울릴 Haptic입니다.
    public let haptic: Haptic

    /// 이 Haptic 앞에 선언한 Motion 수입니다. 그 Motion들이 끝나는 시각에 울립니다.
    public let afterMotionCount: Int

    /// Haptic이 울리는 자리를 만듭니다.
    ///
    /// - Parameters:
    ///   - haptic: 울릴 Haptic입니다.
    ///   - afterMotionCount: 앞에 선언한 Motion 수입니다. `0`이면 재생이 시작될 때 울립니다.
    public init(_ haptic: Haptic, afterMotionCount: Int) {
        self.haptic = haptic
        self.afterMotionCount = max(afterMotionCount, 0)
    }
}

/// 시간표의 절대 시각에 배치한 Haptic입니다.
package struct HapticEvent: Sendable, Equatable {
    let time: Duration
    let target: TargetID
    let haptic: Haptic
}
