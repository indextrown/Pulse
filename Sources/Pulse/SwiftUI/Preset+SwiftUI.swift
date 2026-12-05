import SwiftUI

public extension AnimateEffect {
    /// Target 하나에 이 Effect를 재생합니다.
    @available(*, deprecated, message: "target.play(.bounce)처럼 Target에 재생하세요.")
    @MainActor
    @discardableResult
    func play(on target: PulseTarget) -> PulsePlayback {
        target.play(self)
    }
}

public extension AnimateTransition {
    /// Target 하나에 이 Transition을 재생합니다.
    @available(*, deprecated, message: "target.play(.slide)처럼 Target에 재생하세요.")
    @MainActor
    @discardableResult
    func play(on target: PulseTarget) -> PulsePlayback {
        target.play(self)
    }
}
