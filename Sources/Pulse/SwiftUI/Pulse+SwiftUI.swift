import SwiftUI

public extension Pulse {
    /// SwiftUI Target과 Motion 목록을 연결한 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 SwiftUI Target입니다.
    ///   - playCount: 재생 횟수입니다. 기본값은 `1`입니다.
    ///   - direction: 재생 방향입니다. 기본값은 `.normal`입니다.
    ///   - interruption: Target이 재생 중일 때 새 요청을 다루는 방식입니다. 기본값은 `.replace`입니다.
    ///   - motions: 선언 순서대로 재생할 Motion 목록입니다.
    ///   - haptics: Motion 사이에서 울릴 Haptic입니다. 기본값은 없음입니다.
    @MainActor
    init(
        target: PulseTarget,
        playCount: PlayCount = 1,
        direction: PlayDirection = .normal,
        interruption: InterruptionPolicy = .replace,
        motions: [Motion],
        haptics: [PulseHaptic] = []
    ) {
        self.init(
            target: target.id,
            playCount: playCount,
            direction: direction,
            interruption: interruption,
            motions: motions,
            haptics: haptics
        )
    }

    /// SwiftUI Target과 선언 순서를 보존한 Motion을 연결한 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 SwiftUI Target입니다.
    ///   - playCount: 재생 횟수입니다. 기본값은 `1`입니다.
    ///   - direction: 재생 방향입니다. 기본값은 `.normal`입니다.
    ///   - interruption: Target이 재생 중일 때 새 요청을 다루는 방식입니다. 기본값은 `.replace`입니다.
    ///   - motions: 선언 순서를 보존하는 Motion Builder입니다. `Haptic`도 함께 선언합니다.
    @MainActor
    init(
        target: PulseTarget,
        playCount: PlayCount = 1,
        direction: PlayDirection = .normal,
        interruption: InterruptionPolicy = .replace,
        @MotionBuilder motions: () -> PulseContent
    ) {
        let content = motions()
        self.init(
            target: target,
            playCount: playCount,
            direction: direction,
            interruption: interruption,
            motions: content.motions,
            haptics: content.haptics
        )
    }

    /// 같은 TargetID로 마운트된 SwiftUI Target에서 Pulse를 재생합니다.
    ///
    /// `PulseTarget`으로 만든 Pulse와 `TargetID`로 만든 Pulse 모두 재생할 수 있습니다. 같은
    /// Target에서 재생 중이던 이전 재생은 이 Target을 놓습니다. `interruption`이 `.ignore`이고
    /// Target이 재생 중이면 새로 재생하지 않고 지금 재생을 돌려줍니다. 유효하지 않은 Motion은 디버그
    /// 환경에서 개발 오류로 보고하고, 이미 취소된 재생을 돌려줍니다.
    ///
    /// - Returns: pause · resume · seek · cancel과 진행도를 다루는 재생 핸들입니다.
    @MainActor
    @discardableResult
    func play() -> PulsePlayback {
        SwiftUITargetRegistry.shared.play(
            PlaybackDefinitionSnapshot(pulse: self),
            caller: "Pulse.play()"
        )
    }

    /// Pulse를 재생하고, 재생이 끝나면(finished 또는 cancelled) `completion`을 부릅니다.
    ///
    /// `completion`은 상태가 바뀐 뒤 다음 런루프에서 불러요. 같은 Target에 새 재생이 오면 이 재생은
    /// `.cancelled`로 끝납니다.
    ///
    /// - Parameter completion: 끝난 상태를 받습니다.
    /// - Returns: pause · resume · seek · cancel과 진행도를 다루는 재생 핸들입니다.
    @available(*, deprecated, message: "play().onCompletion { }을 쓰세요.")
    @MainActor
    @discardableResult
    func play(completion: @escaping @MainActor (PulsePlayback.State) -> Void) -> PulsePlayback {
        play().onCompletion(completion)
    }

    /// Variable 값을 넘겨 Pulse를 재생합니다. `resolving(variables).play()`와 같습니다.
    ///
    /// ```swift
    /// Pulse(target: badgeTarget) {
    ///     Motion(.scale(from: 1, to: .variable("selectedScale")), easing: .spring(.quick))
    /// }
    /// .play(variables: ["selectedScale": isLarge ? 1.3 : 1.1])
    /// ```
    ///
    /// 값을 넘기지 않은 Variable이 남으면 디버그 환경에서 개발 오류로 보고하고 이미 취소된 재생을 돌려줍니다.
    @MainActor
    @discardableResult
    func play(variables: [String: Double]) -> PulsePlayback {
        resolving(variables).play()
    }
}
