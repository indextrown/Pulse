/// Pulse가 적용될 대상을 식별하는 값입니다.
///
/// `TargetID`는 UIKit이나 SwiftUI 객체를 직접 참조하지 않습니다. 플랫폼별 Renderer가
/// 이 식별자를 실제 UI 대상과 연결합니다.
public struct TargetID: Sendable, Hashable {
    /// 대상의 안정적인 식별 값입니다.
    public let rawValue: String

    /// 새로운 대상 식별자를 만듭니다.
    ///
    /// - Parameter rawValue: 플랫폼별 Renderer가 대상과 연결할 식별 값입니다.
    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }
}

/// Pulse에 포함할 Motion과 Preset을 선언한 순서대로 모읍니다.
@resultBuilder
public enum MotionBuilder {
    /// 하나의 Motion을 Builder 구성 요소로 변환합니다.
    public static func buildExpression(_ expression: Motion) -> [Motion] {
        [expression]
    }

    /// AnimateTransition을 선언된 Motion 목록으로 변환합니다.
    public static func buildExpression(
        _ expression: AnimateTransition
    ) -> [Motion] {
        expression.motions
    }

    /// Builder에 선언한 Motion과 Preset을 하나의 Motion 배열로 합칩니다.
    public static func buildBlock(_ components: [Motion]...) -> [Motion] {
        components.flatMap { $0 }
    }
}

enum PulsePlaybackFailure: Error {
    case releasedTarget
}

/// 하나의 대상에 순서대로 적용할 Motion 묶음입니다.
///
/// `Pulse`는 재생할 대상과 Motion의 선언 순서를 보존합니다. `TargetID`로 만든 Pulse는
/// 플랫폼 Renderer가 실행하고, `PulseTarget`으로 만든 Pulse는 `play()`로 직접 실행합니다.
public struct Pulse: Hashable {
    typealias Playback = @MainActor (Pulse) throws -> Void

    /// Motion을 적용할 대상의 식별자입니다.
    public let target: TargetID

    /// 선언한 순서대로 재생할 Motion 목록입니다.
    public let motions: [Motion]

    private let playback: Playback?
    private let playbackTargetReference: PulsePlaybackTargetReference?

    /// 새로운 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 대상의 식별자입니다.
    ///   - motions: 선언 순서대로 재생할 Motion 목록입니다.
    public init(target: TargetID, motions: [Motion]) {
        self.target = target
        self.motions = motions
        self.playback = nil
        self.playbackTargetReference = nil
    }

    /// Motion을 선언한 순서대로 모아 새로운 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 대상의 식별자입니다.
    ///   - motions: 선언 순서를 보존하는 Motion Builder입니다.
    public init(
        target: TargetID,
        @MotionBuilder motions: () -> [Motion]
    ) {
        self.init(target: target, motions: motions())
    }

    @MainActor
    init(
        target: TargetID,
        motions: [Motion],
        playbackTarget: any PulsePlaybackTarget,
        playback: @escaping Playback
    ) {
        self.target = target
        self.motions = motions
        self.playback = playback
        self.playbackTargetReference = PulsePlaybackTargetReference(
            target: playbackTarget
        )
    }

    /// 연결된 Target에서 Pulse를 재생합니다.
    ///
    /// `PulseTarget`으로 만든 Pulse만 직접 재생할 수 있습니다. `TargetID`로 만든 Pulse와
    /// 유효하지 않은 Motion은 디버그 환경에서 개발 오류로 보고하고 재생하지 않습니다.
    /// Target의 생명주기가 끝났다면 아무 동작도 하지 않습니다.
    @MainActor
    public func play() {
        guard let playback else {
            assertionFailure("Pulse.play() requires a bound PulseTarget: \(target.rawValue)")
            return
        }

        do {
            try PlaybackRuntimeSelector.run(
                legacy: {
                    try playback(self)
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

    @MainActor
    var hasPlaybackTarget: Bool {
        playbackTargetReference != nil
    }

    @MainActor
    var resolvedPlaybackTarget: (any PulsePlaybackTarget)? {
        playbackTargetReference?.target
    }

    /// 두 Pulse의 Target과 Motion 선언이 같은지 비교합니다.
    ///
    /// SwiftUI Target과 연결된 재생 동작은 비교에 포함하지 않습니다.
    public static func == (lhs: Pulse, rhs: Pulse) -> Bool {
        lhs.target == rhs.target && lhs.motions == rhs.motions
    }

    /// Pulse의 Target과 Motion 선언을 Hasher에 추가합니다.
    ///
    /// SwiftUI Target과 연결된 재생 동작은 Hash에 포함하지 않습니다.
    public func hash(into hasher: inout Hasher) {
        hasher.combine(target)
        hasher.combine(motions)
    }
}
