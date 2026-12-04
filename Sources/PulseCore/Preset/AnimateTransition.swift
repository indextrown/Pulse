/// Target을 초기 상태에서 최종 상태로 바꾸는 재사용 가능한 Motion Preset입니다.
///
/// `AnimateTransition`은 직접 재생하지 않습니다. `Pulse`의 Motion Builder 안에서
/// 하나 이상의 `Motion`으로 풀리며, 재생이 끝나면 Target은 최종 상태를 유지합니다.
///
/// 기본 Preset은 등장 동작입니다. 퇴장은 `reversed`로 만듭니다.
///
/// ```swift
/// Pulse(target: cardTarget) { AnimateTransition.slide }           // 등장
/// Pulse(target: cardTarget) { AnimateTransition.slide.reversed }  // 퇴장
/// ```
public struct AnimateTransition: Sendable {
    /// 이 Preset이 풀리는 Motion 목록입니다. 선언 순서대로 재생합니다.
    public let motions: [Motion]

    private init(motions: [Motion]) {
        self.motions = motions
    }

    /// 거꾸로 재생하는 Transition입니다. 등장 Preset을 퇴장으로 바꿀 때 씁니다.
    ///
    /// Motion 순서를 뒤집고 각 Motion의 시작값과 끝값을 바꿉니다. Easing · Duration · Delay는
    /// 각 Motion에 그대로 남습니다. 재생이 끝나면 Target은 등장 전 상태(예: 투명)를 유지합니다.
    public var reversed: AnimateTransition {
        AnimateTransition(motions: motions.reversed().map(\.reversed))
    }

    /// 투명한 Target을 현재 위치와 크기에서 나타냅니다.
    public static var fade: AnimateTransition {
        AnimateTransition(
            motions: [
                Motion(
                    properties: [.opacity(from: 0, to: 1)],
                    easing: .bezier(.out),
                    duration: 0.25
                )
            ]
        )
    }

    /// 작고 투명한 Target을 원래 크기로 나타냅니다.
    public static var scale: AnimateTransition {
        AnimateTransition(
            motions: [
                Motion(
                    properties: [
                        .opacity(from: 0, to: 1),
                        .scale(from: 0.9, to: 1)
                    ],
                    easing: .spring(.basic)
                )
            ]
        )
    }

    /// 아래쪽에 있는 투명한 Target을 원래 위치로 이동하며 나타냅니다.
    public static var slide: AnimateTransition {
        AnimateTransition(
            motions: [
                Motion(
                    properties: [
                        .opacity(from: 0, to: 1),
                        .translateY(from: 16, to: 0)
                    ],
                    easing: .bezier(.out),
                    duration: 0.25
                )
            ]
        )
    }
}
