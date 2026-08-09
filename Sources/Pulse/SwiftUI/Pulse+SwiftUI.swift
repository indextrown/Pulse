import SwiftUI

public extension Pulse {
    /// SwiftUI Target과 Motion 목록을 연결한 Pulse를 만듭니다.
    ///
    /// 이 initializer로 만든 Pulse는 별도의 `PulsePlayer` 없이 `play()`로 재생할 수 있습니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 SwiftUI Target입니다.
    ///   - motions: 선언 순서대로 재생할 Motion 목록입니다.
    @MainActor
    init(target: PulseTarget, motions: [Motion]) {
        let storage = target.resolvedStorage

        self.init(
            target: target.id,
            motions: motions,
            playbackTarget: storage,
            playback: { [weak storage] pulse in
                guard let storage else {
                    throw PulsePlaybackFailure.releasedTarget
                }

                try storage.player.play(pulse, on: storage)
            }
        )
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
}
