/// Target의 기본 상태를 유지한 채 강조 · 피드백 · 반응을 전달하는 재사용 가능한 Motion Preset입니다.
///
/// `AnimateEffect`는 직접 재생하지 않습니다. `Pulse`의 Motion Builder 안에서 Motion으로 풀립니다.
/// 모든 Effect는 바꾼 Property를 기본 상태(배율 1, 이동 0, 회전 0)에서 시작해 기본 상태로 돌려놓으므로,
/// 이미 보이는 Target에 재생해도 끝난 뒤 모습이 그대로입니다. 투명도는 바꾸지 않습니다.
///
/// ```swift
/// Pulse(target: likeTarget) {
///     AnimateEffect.bounce
/// }
/// .play()
/// ```
public struct AnimateEffect: Sendable {
    /// 이 Preset이 풀리는 Motion 목록입니다. 선언 순서대로 재생합니다.
    public let motions: [Motion]

    private init(motions: [Motion]) {
        self.motions = motions
    }

    /// 살짝 커졌다가 돌아옵니다. 탭이나 값 변경을 알릴 때 씁니다.
    public static var pop: AnimateEffect {
        AnimateEffect(motions: [
            Motion(properties: [.scale(from: 1, to: 1.08)], easing: .bezier(.out), duration: 0.12),
            Motion(properties: [.scale(from: 1.08, to: 1)], easing: .spring(.basic))
        ])
    }

    /// 위로 튀었다가 반동하며 내려옵니다. 좋아요나 추가처럼 긍정적인 반응에 씁니다.
    public static var bounce: AnimateEffect {
        AnimateEffect(motions: [
            Motion(properties: [.translateY(from: 0, to: -12)], easing: .bezier(.out), duration: 0.15),
            Motion(properties: [.translateY(from: -12, to: 0)], easing: .spring(.large))
        ])
    }

    /// 좌우로 기울었다가 돌아옵니다. 눈길을 끌 때 씁니다.
    public static var wiggle: AnimateEffect {
        AnimateEffect(motions: [
            Motion(properties: [.rotation(from: 0, to: 6)], easing: .bezier(.ease), duration: 0.06),
            Motion(properties: [.rotation(from: 6, to: -6)], easing: .bezier(.ease), duration: 0.12),
            Motion(properties: [.rotation(from: -6, to: 4)], easing: .bezier(.ease), duration: 0.1),
            Motion(properties: [.rotation(from: 4, to: 0)], easing: .spring(.quick))
        ])
    }

    /// 좌우로 짧게 떨립니다. 잘못된 입력이나 거절을 알릴 때 씁니다.
    public static var shiver: AnimateEffect {
        AnimateEffect(motions: [
            Motion(properties: [.translateX(from: 0, to: 6)], easing: .bezier(.ease), duration: 0.05),
            Motion(properties: [.translateX(from: 6, to: -6)], easing: .bezier(.ease), duration: 0.08),
            Motion(properties: [.translateX(from: -6, to: 4)], easing: .bezier(.ease), duration: 0.07),
            Motion(properties: [.translateX(from: 4, to: -2)], easing: .bezier(.ease), duration: 0.06),
            Motion(properties: [.translateX(from: -2, to: 0)], easing: .bezier(.out), duration: 0.05)
        ])
    }

    /// 천천히 떠올랐다가 내려옵니다. 반복 재생해 대기 중인 요소를 표시할 때 씁니다.
    public static var float: AnimateEffect {
        AnimateEffect(motions: [
            Motion(properties: [.translateY(from: 0, to: -6)], easing: .bezier(.ease), duration: 0.8),
            Motion(properties: [.translateY(from: -6, to: 0)], easing: .bezier(.ease), duration: 0.8)
        ])
    }

    /// 살짝 커졌다가 돌아옵니다.
    @available(*, deprecated, renamed: "pop")
    public static var pulse: AnimateEffect {
        pop
    }
}
