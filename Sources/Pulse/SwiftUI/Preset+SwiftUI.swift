import SwiftUI

public extension AnimateEffect {
    /// Target 하나에 이 Effect를 재생합니다. `Pulse(target:) { effect }.play()`와 같습니다.
    ///
    /// ```swift
    /// AnimateEffect.bounce.play(on: likeTarget)
    /// ```
    @MainActor
    @discardableResult
    func play(on target: PulseTarget) -> PulsePlayback {
        Pulse(target: target) { self }.play()
    }
}

public extension AnimateTransition {
    /// Target 하나에 이 Transition을 재생합니다. `Pulse(target:) { transition }.play()`와 같습니다.
    ///
    /// ```swift
    /// AnimateTransition.slide.reversed.play(on: cardTarget)
    /// ```
    @MainActor
    @discardableResult
    func play(on target: PulseTarget) -> PulsePlayback {
        Pulse(target: target) { self }.play()
    }
}
