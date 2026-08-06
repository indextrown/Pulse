import Foundation

/// 하나의 시간 구간에서 여러 Property가 어떻게 변하는지 설명하는 Target 독립적인 값입니다.
///
/// `Motion`은 직접 재생하지 않습니다. Property 변화, Easing, Duration, Delay를 함께
/// 보존하며 이후 `Pulse`와 플랫폼 Renderer가 이 설명을 실행에 사용합니다.
public struct Motion: Hashable {
    /// 같은 시간 구간에 함께 변경되는 Property 목록입니다.
    public let properties: [MotionProperty]

    /// Property 변화의 시간 진행 방식을 정의하는 Easing입니다.
    public let easing: Easing

    /// Delay를 제외한 Property 변화의 재생 시간입니다.
    ///
    /// Bezier Motion은 값을 반드시 지정합니다. Spring Motion은 `nil`이면 Easing Token의
    /// 기본 재생 시간을 사용합니다.
    public let duration: TimeInterval?

    /// Motion 재생을 시작하기 전에 기다리는 시간입니다.
    public let delay: TimeInterval

    /// 새로운 Motion 설명을 만듭니다.
    ///
    /// - Parameters:
    ///   - properties: 같은 시간 구간에 함께 변경할 Property 목록입니다.
    ///   - easing: Property 변화에 적용할 시간 진행 방식입니다.
    ///   - duration: Delay를 제외한 재생 시간입니다. Spring Motion은 `nil`일 때 Token의
    ///     기본 재생 시간을 사용합니다.
    ///   - delay: 재생 시작 전 대기 시간입니다. 기본값은 `0`입니다.
    public init(
        properties: [MotionProperty],
        easing: Easing,
        duration: TimeInterval? = nil,
        delay: TimeInterval = 0
    ) {
        if case .bezier = easing {
            precondition(duration != nil, "Bezier Motion requires an explicit duration.")
        }

        self.properties = properties
        self.easing = easing
        self.duration = duration
        self.delay = delay
    }
}

public enum MotionProperty: Hashable {
    case opacity(from: Double, to: Double)
    case scale(from: Double, to: Double)
    case translateX(from: Double, to: Double)
    case translateY(from: Double, to: Double)
}
