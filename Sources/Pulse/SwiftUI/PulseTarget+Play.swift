import SwiftUI

public extension PulseTarget {
    /// 이 Target에 Motion을 선언 순서대로 재생합니다.
    ///
    /// `Pulse(target: self) { ... }.play()`와 같습니다. 여러 Target을 한 시간표로 묶을 때는
    /// `Timeline`과 `Pulse(target:)`을 씁니다.
    ///
    /// ```swift
    /// card.play {
    ///     AnimateTransition.slide
    ///     Haptic.selection
    /// }
    ///
    /// badge.play(playCount: 3, direction: .alternate) {
    ///     Motion(properties: [.scale(from: 1, to: 1.1)], easing: .bezier(.ease), duration: 0.2)
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - playCount: 재생 횟수입니다. 기본값은 `1`입니다.
    ///   - direction: 재생 방향입니다. 기본값은 `.normal`입니다.
    ///   - interruption: 이 Target이 재생 중일 때 새 요청을 다루는 방식입니다. 기본값은 `.replace`입니다.
    ///   - variables: Motion에 쓴 Variable의 값입니다. 기본값은 없음입니다.
    ///   - motions: 선언 순서를 보존하는 Motion Builder입니다. `Haptic`도 함께 선언합니다.
    /// - Returns: pause · resume · seek · cancel과 진행도를 다루는 재생 핸들입니다.
    @discardableResult
    func play(
        playCount: PlayCount = 1,
        direction: PlayDirection = .normal,
        interruption: InterruptionPolicy = .replace,
        variables: [String: Double] = [:],
        @MotionBuilder _ motions: () -> PulseContent
    ) -> PulsePlayback {
        let content = motions()
        return Pulse(
            target: self,
            playCount: playCount,
            direction: direction,
            interruption: interruption,
            motions: content.motions,
            haptics: content.haptics
        )
        .play(variables: variables)
    }

    /// 이 Target에 Effect Preset을 재생합니다.
    ///
    /// ```swift
    /// Button("Like") { likeButton.play(.bounce) }
    /// icon.play(.float, playCount: .infinite)
    /// ```
    @discardableResult
    func play(
        _ effect: AnimateEffect,
        playCount: PlayCount = 1,
        direction: PlayDirection = .normal,
        interruption: InterruptionPolicy = .replace
    ) -> PulsePlayback {
        play(playCount: playCount, direction: direction, interruption: interruption) { effect }
    }

    /// 이 Target에 Transition Preset을 재생합니다.
    ///
    /// ```swift
    /// card.play(.slide)
    /// card.play(.slide.reversed).onCompletion { _ in isCardShown = false }
    /// ```
    @discardableResult
    func play(
        _ transition: AnimateTransition,
        interruption: InterruptionPolicy = .replace
    ) -> PulsePlayback {
        play(interruption: interruption) { transition }
    }
}
