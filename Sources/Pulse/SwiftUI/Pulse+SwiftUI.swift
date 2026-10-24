import SwiftUI

enum PulsePlaybackFailure: Error {
    case releasedTarget
}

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
        self.init(
            target: target.id,
            motions: motions,
            binding: target.resolvedStorage.binding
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

    /// 연결된 Target에서 Pulse를 재생합니다.
    ///
    /// `PulseTarget`으로 만든 Pulse만 직접 재생할 수 있습니다. `TargetID`로 만든 Pulse와
    /// 유효하지 않은 Motion은 디버그 환경에서 개발 오류로 보고하고 재생하지 않습니다.
    /// Target의 생명주기가 끝났다면 아무 동작도 하지 않습니다.
    @MainActor
    func play() {
        guard hasPlaybackTarget else {
            assertionFailure("Pulse.play() requires a bound PulseTarget: \(target.rawValue)")
            return
        }

        do {
            try PlaybackRuntimeSelector.run(
                legacy: {
                    guard let store = resolvedPlaybackTarget else {
                        throw PulsePlaybackFailure.releasedTarget
                    }

                    try PulsePlayer().play(self, on: store)
                },
                runtimeV2: {
                    _ = try PlaybackRuntime.shared.play(
                        definition: PlaybackDefinitionSnapshot(pulse: self),
                        bindings: TargetBindingSnapshot(pulse: self)
                    )
                }
            )
        } catch PulsePlaybackFailure.releasedTarget {
            return
        } catch PlaybackRuntimeError.binding(.releasedTarget) {
            return
        } catch {
            assertionFailure("Pulse.play() failed: \(error)")
        }
    }
}

extension Pulse {
    @MainActor
    var hasPlaybackTarget: Bool {
        binding != nil
    }

    @MainActor
    var resolvedPlaybackTarget: SwiftUITargetStore? {
        binding.flatMap { SwiftUITargetRegistry.shared.store(for: $0) }
    }
}
