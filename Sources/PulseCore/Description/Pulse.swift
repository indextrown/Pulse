import Foundation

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

    /// AnimateEffect를 선언된 Motion 목록으로 변환합니다.
    public static func buildExpression(
        _ expression: AnimateEffect
    ) -> [Motion] {
        expression.motions
    }

    /// Builder에 선언한 Motion과 Preset을 하나의 Motion 배열로 합칩니다.
    public static func buildBlock(_ components: [Motion]...) -> [Motion] {
        components.flatMap { $0 }
    }
}

/// Pulse를 몇 번 재생할지입니다. 정수 리터럴로 쓸 수 있습니다(`playCount: 3`).
public enum PlayCount: Sendable, Hashable, ExpressibleByIntegerLiteral {
    /// 정한 횟수만큼 재생합니다. 1 이상이어야 합니다.
    case times(Int)

    /// 멈추거나 취소할 때까지 반복합니다. Timeline 안에서는 쓸 수 없습니다.
    case infinite

    public init(integerLiteral value: Int) {
        self = .times(value)
    }
}

/// 반복할 때 Motion 목록을 재생하는 방향입니다.
public enum PlayDirection: Sendable, Hashable {
    /// 선언한 순서대로 재생합니다.
    case normal

    /// 거꾸로 재생합니다. Motion 순서를 뒤집고 각 Motion의 시작값과 끝값을 바꿉니다.
    case reverse

    /// 첫 회는 선언 순서대로, 다음 회는 거꾸로 번갈아 재생합니다.
    case alternate
}

/// 같은 Target이 재생 중일 때 새 재생 요청을 다루는 방식입니다.
public enum InterruptionPolicy: Sendable, Hashable {
    /// 새 재생이 Target을 가져가고 처음부터 재생합니다. 기본값입니다.
    case replace

    /// Target이 재생 중이면 새 요청을 무시하고 지금 재생을 계속합니다.
    case ignore
}

/// 하나의 대상에 순서대로 적용할 Motion 묶음입니다.
///
/// `Pulse`는 재생할 대상과 Motion의 선언 순서, 재생 정책(횟수 · 방향 · 중단 정책)을 보존하는
/// 값입니다. 플랫폼 Adapter는 같은 `TargetID`로 마운트된 대상을 찾아 재생합니다.
///
/// ```swift
/// Pulse(target: badgeTarget, playCount: 3, direction: .alternate) {
///     Motion(properties: [.scale(from: 1, to: 1.1)], easing: .bezier(.ease), duration: 0.2)
/// }
/// ```
public struct Pulse: Sendable, Hashable {
    /// Motion을 적용할 대상의 식별자입니다.
    public let target: TargetID

    /// 선언한 순서대로 재생할 Motion 목록입니다.
    public let motions: [Motion]

    /// 재생 횟수입니다. 기본값은 `1`입니다.
    public let playCount: PlayCount

    /// 재생 방향입니다. 기본값은 `.normal`입니다.
    public let direction: PlayDirection

    /// Target이 재생 중일 때 이 Pulse의 재생 요청을 다루는 방식입니다. 기본값은 `.replace`입니다.
    public let interruption: InterruptionPolicy

    /// 새로운 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 대상의 식별자입니다.
    ///   - playCount: 재생 횟수입니다. 기본값은 `1`입니다.
    ///   - direction: 재생 방향입니다. 기본값은 `.normal`입니다.
    ///   - interruption: Target이 재생 중일 때 새 요청을 다루는 방식입니다. 기본값은 `.replace`입니다.
    ///   - motions: 선언 순서대로 재생할 Motion 목록입니다.
    public init(
        target: TargetID,
        playCount: PlayCount = 1,
        direction: PlayDirection = .normal,
        interruption: InterruptionPolicy = .replace,
        motions: [Motion]
    ) {
        self.target = target
        self.motions = motions
        self.playCount = playCount
        self.direction = direction
        self.interruption = interruption
    }

    /// Motion을 선언한 순서대로 모아 새로운 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 대상의 식별자입니다.
    ///   - playCount: 재생 횟수입니다. 기본값은 `1`입니다.
    ///   - direction: 재생 방향입니다. 기본값은 `.normal`입니다.
    ///   - interruption: Target이 재생 중일 때 새 요청을 다루는 방식입니다. 기본값은 `.replace`입니다.
    ///   - motions: 선언 순서를 보존하는 Motion Builder입니다.
    public init(
        target: TargetID,
        playCount: PlayCount = 1,
        direction: PlayDirection = .normal,
        interruption: InterruptionPolicy = .replace,
        @MotionBuilder motions: () -> [Motion]
    ) {
        self.init(
            target: target,
            playCount: playCount,
            direction: direction,
            interruption: interruption,
            motions: motions()
        )
    }
}
