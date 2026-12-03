import SwiftUI

public extension Pulse {
    /// SwiftUI Target과 Motion 목록을 연결한 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 SwiftUI Target입니다.
    ///   - motions: 선언 순서대로 재생할 Motion 목록입니다.
    @MainActor
    init(target: PulseTarget, motions: [Motion]) {
        self.init(target: target.id, motions: motions)
    }

    /// SwiftUI Target과 선언 순서를 보존한 Motion을 연결한 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 SwiftUI Target입니다.
    ///   - motions: 선언 순서를 보존하는 Motion Builder입니다.
    @MainActor
    init(
        target: PulseTarget,
        @MotionBuilder motions: () -> [Motion]
    ) {
        self.init(target: target, motions: motions())
    }

    /// 같은 TargetID로 마운트된 SwiftUI Target에서 Pulse를 재생합니다.
    ///
    /// `PulseTarget`으로 만든 Pulse와 `TargetID`로 만든 Pulse 모두 재생할 수 있습니다. 같은
    /// Target에서 재생 중이던 이전 재생은 이 Target을 놓습니다. 유효하지 않은 Motion은 디버그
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
}
