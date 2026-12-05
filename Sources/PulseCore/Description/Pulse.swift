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

/// `TargetID` 자리에 문자열을 바로 씁니다. `"hero-card"`는 이름이 `hero-card`인 TargetID예요.
///
/// ```swift
/// Pulse(target: "hero-card") { AnimateEffect.pop }
/// ```
extension TargetID: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self.init(value)
    }
}

/// Motion Builder에 선언한 요소 하나입니다. Motion 또는 Haptic입니다.
public struct PulseStep: Sendable, Hashable {
    enum Kind: Sendable, Hashable {
        case motion(Motion)
        case haptic(Haptic)
    }

    let kind: Kind
}

/// Motion Builder가 모은 Motion과 Haptic의 자리입니다.
public struct PulseContent: Sendable, Hashable {
    /// 선언한 순서대로 재생할 Motion 목록입니다.
    public let motions: [Motion]

    /// 선언한 자리에서 울릴 Haptic 목록입니다.
    public let haptics: [PulseHaptic]

    init(steps: [PulseStep]) {
        var motions: [Motion] = []
        var haptics: [PulseHaptic] = []
        for step in steps {
            switch step.kind {
            case .motion(let motion):
                motions.append(motion)
            case .haptic(let haptic):
                haptics.append(PulseHaptic(haptic, afterMotionCount: motions.count))
            }
        }
        self.motions = motions
        self.haptics = haptics
    }
}

/// Pulse에 포함할 Motion · Preset · Haptic을 선언한 순서대로 모읍니다.
@resultBuilder
public enum MotionBuilder {
    /// 하나의 Motion을 Builder 구성 요소로 변환합니다.
    public static func buildExpression(_ expression: Motion) -> [PulseStep] {
        [PulseStep(kind: .motion(expression))]
    }

    /// AnimateTransition을 선언된 Motion 목록으로 변환합니다.
    public static func buildExpression(
        _ expression: AnimateTransition
    ) -> [PulseStep] {
        expression.motions.map { PulseStep(kind: .motion($0)) }
    }

    /// AnimateEffect를 선언된 Motion 목록으로 변환합니다.
    public static func buildExpression(
        _ expression: AnimateEffect
    ) -> [PulseStep] {
        expression.motions.map { PulseStep(kind: .motion($0)) }
    }

    /// Haptic을 선언한 자리에 둡니다.
    public static func buildExpression(_ expression: Haptic) -> [PulseStep] {
        [PulseStep(kind: .haptic(expression))]
    }

    /// Builder에 선언한 요소를 선언 순서대로 합칩니다.
    public static func buildBlock(_ components: [PulseStep]...) -> [PulseStep] {
        components.flatMap { $0 }
    }

    /// `if`가 참이면 그 안의 요소를, 거짓이면 아무 요소도 넣지 않습니다.
    public static func buildOptional(_ component: [PulseStep]?) -> [PulseStep] {
        component ?? []
    }

    /// `if`-`else`와 `switch`에서 참인 첫 가지의 요소를 넣습니다.
    public static func buildEither(first component: [PulseStep]) -> [PulseStep] {
        component
    }

    /// `if`-`else`와 `switch`에서 참인 나머지 가지의 요소를 넣습니다.
    public static func buildEither(second component: [PulseStep]) -> [PulseStep] {
        component
    }

    /// `for` 반복마다 나온 요소를 선언 순서대로 이어 붙입니다.
    public static func buildArray(_ components: [[PulseStep]]) -> [PulseStep] {
        components.flatMap { $0 }
    }

    /// `if #available` 가지의 요소를 그대로 넣습니다.
    public static func buildLimitedAvailability(_ component: [PulseStep]) -> [PulseStep] {
        component
    }

    /// Motion과 Haptic의 자리를 함께 돌려줍니다.
    public static func buildFinalResult(_ component: [PulseStep]) -> PulseContent {
        PulseContent(steps: component)
    }

    /// Motion만 돌려줍니다. Haptic은 빠집니다.
    public static func buildFinalResult(_ component: [PulseStep]) -> [Motion] {
        PulseContent(steps: component).motions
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
///     Motion(.scale(from: 1, to: 1.1), easing: .bezier(.ease), duration: 0.2)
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

    /// Motion 사이에서 울릴 Haptic입니다. Motion Builder에 선언한 `Haptic`이 여기에 들어갑니다.
    public let haptics: [PulseHaptic]

    /// 새로운 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 대상의 식별자입니다.
    ///   - playCount: 재생 횟수입니다. 기본값은 `1`입니다.
    ///   - direction: 재생 방향입니다. 기본값은 `.normal`입니다.
    ///   - interruption: Target이 재생 중일 때 새 요청을 다루는 방식입니다. 기본값은 `.replace`입니다.
    ///   - motions: 선언 순서대로 재생할 Motion 목록입니다.
    ///   - haptics: Motion 사이에서 울릴 Haptic입니다. 기본값은 없음입니다.
    public init(
        target: TargetID,
        playCount: PlayCount = 1,
        direction: PlayDirection = .normal,
        interruption: InterruptionPolicy = .replace,
        motions: [Motion],
        haptics: [PulseHaptic] = []
    ) {
        self.target = target
        self.motions = motions
        self.playCount = playCount
        self.direction = direction
        self.interruption = interruption
        self.haptics = haptics
    }

    /// Motion을 선언한 순서대로 모아 새로운 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 대상의 식별자입니다.
    ///   - playCount: 재생 횟수입니다. 기본값은 `1`입니다.
    ///   - direction: 재생 방향입니다. 기본값은 `.normal`입니다.
    ///   - interruption: Target이 재생 중일 때 새 요청을 다루는 방식입니다. 기본값은 `.replace`입니다.
    ///   - motions: 선언 순서를 보존하는 Motion Builder입니다. `Haptic`도 함께 선언합니다.
    public init(
        target: TargetID,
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
}

public extension Pulse {
    /// Motion에 쓴 Variable 이름입니다.
    var variableNames: Set<String> {
        motions.reduce(into: []) { $0.formUnion($1.variableNames) }
    }

    /// `variables`에 이름이 있는 Variable을 숫자로 바꾼 Pulse입니다. 없는 이름은 그대로 둡니다.
    ///
    /// ```swift
    /// let pulse = Pulse(target: "badge") {
    ///     Motion(.scale(from: 1, to: .variable("selectedScale")), easing: .spring(.quick))
    /// }
    /// let resolved = pulse.resolving(["selectedScale": 1.2])
    /// ```
    func resolving(_ variables: [String: Double]) -> Pulse {
        Pulse(
            target: target,
            playCount: playCount,
            direction: direction,
            interruption: interruption,
            motions: motions.map { $0.resolving(variables) },
            haptics: haptics
        )
    }
}
