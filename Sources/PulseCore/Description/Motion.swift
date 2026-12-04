import Foundation

/// 하나의 시간 구간에서 여러 Property가 어떻게 변하는지 설명하는 Target 독립적인 값입니다.
///
/// `Motion`은 직접 재생하지 않습니다. Property 변화, Easing, Duration, Delay를 함께
/// 보존하며 이후 `Pulse`와 플랫폼 Renderer가 이 설명을 실행에 사용합니다.
public struct Motion: Sendable, Hashable {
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
        self.properties = properties
        self.easing = easing
        self.duration = duration
        self.delay = delay
    }

    /// 모든 Property의 시작값과 끝값을 바꾼 Motion입니다. Easing · Duration · Delay는 그대로입니다.
    ///
    /// 등장 Motion을 퇴장 Motion으로 바꿀 때 씁니다.
    ///
    /// ```swift
    /// entrance.reversed  // opacity 0 → 1이 1 → 0으로
    /// ```
    public var reversed: Motion {
        Motion(
            properties: properties.map(\.reversed),
            easing: easing,
            duration: duration,
            delay: delay
        )
    }
}

/// Motion이 바꾸는 UI 값의 시작점과 끝점입니다.
public enum MotionProperty: Sendable, Hashable {
    /// MotionProperty가 변경하는 값의 종류입니다.
    public enum Kind: Sendable, Hashable {
        /// 투명도 값입니다.
        case opacity

        /// 배율 값입니다.
        case scale

        /// 가로 위치 이동값입니다.
        case translateX

        /// 세로 위치 이동값입니다.
        case translateY

        /// 회전 각도(도)입니다.
        case rotation
    }

    /// 투명도를 `from`에서 `to`로 바꿉니다.
    case opacity(from: Double, to: Double)

    /// 배율을 `from`에서 `to`로 바꿉니다.
    case scale(from: Double, to: Double)

    /// 가로 위치를 `from`에서 `to`로 이동합니다.
    case translateX(from: Double, to: Double)

    /// 세로 위치를 `from`에서 `to`로 이동합니다.
    case translateY(from: Double, to: Double)

    /// 회전 각도를 `from`도에서 `to`도로 바꿉니다. 양수는 시계 방향입니다.
    case rotation(from: Double, to: Double)

    /// 시작값과 끝값을 바꾼 Property입니다.
    public var reversed: MotionProperty {
        switch self {
        case .opacity(let from, let to):
            .opacity(from: to, to: from)
        case .scale(let from, let to):
            .scale(from: to, to: from)
        case .translateX(let from, let to):
            .translateX(from: to, to: from)
        case .translateY(let from, let to):
            .translateY(from: to, to: from)
        case .rotation(let from, let to):
            .rotation(from: to, to: from)
        }
    }

    /// MotionProperty가 변경하는 값의 종류입니다.
    public var kind: Kind {
        switch self {
        case .opacity:
            .opacity
        case .scale:
            .scale
        case .translateX:
            .translateX
        case .translateY:
            .translateY
        case .rotation:
            .rotation
        }
    }
}

/// Target에 적용할 수 있는 MotionProperty 값의 묶음입니다.
///
/// `MotionValues`는 플랫폼 UI 객체를 참조하지 않습니다. Renderer는 이 값을 SwiftUI,
/// UIKit 등 플랫폼별 상태에 연결합니다.
public struct MotionValues: Sendable, Hashable {
    /// Target의 투명도입니다. 기본값은 `1`입니다.
    public private(set) var opacity: Double

    /// Target의 배율입니다. 기본값은 `1`입니다.
    public private(set) var scale: Double

    /// Target의 가로 이동값입니다. 기본값은 `0`입니다.
    public private(set) var translateX: Double

    /// Target의 세로 이동값입니다. 기본값은 `0`입니다.
    public private(set) var translateY: Double

    /// Target의 회전 각도(도)입니다. 기본값은 `0`입니다.
    public private(set) var rotation: Double

    /// Identity 상태의 MotionValues를 만듭니다.
    public init(
        opacity: Double = 1,
        scale: Double = 1,
        translateX: Double = 0,
        translateY: Double = 0,
        rotation: Double = 0
    ) {
        self.opacity = opacity
        self.scale = scale
        self.translateX = translateX
        self.translateY = translateY
        self.rotation = rotation
    }

    /// Motion에 선언한 각 Property의 시작값을 적용합니다.
    public mutating func applyStartValues(of motion: Motion) {
        for property in motion.properties {
            applyStartValue(of: property)
        }
    }

    /// Motion에 선언한 각 Property의 끝값을 적용합니다.
    public mutating func applyEndValues(of motion: Motion) {
        for property in motion.properties {
            applyEndValue(of: property)
        }
    }

    /// Motion에 선언한 Property만 시작값과 끝값 사이의 `progress` 지점 값으로 바꾼 결과입니다.
    ///
    /// `progress`는 Easing 곡선의 출력이라 `back`이나 Spring 반동에서는 0~1을 넘을 수 있고,
    /// 넘은 만큼 그대로 적용합니다. 선언하지 않은 Property는 지금 값을 유지합니다.
    func interpolating(_ motion: Motion, progress: Double) -> MotionValues {
        var values = self
        for property in motion.properties {
            switch property {
            case .opacity(let from, let to):
                values.opacity = Self.lerp(from, to, progress)
            case .scale(let from, let to):
                values.scale = Self.lerp(from, to, progress)
            case .translateX(let from, let to):
                values.translateX = Self.lerp(from, to, progress)
            case .translateY(let from, let to):
                values.translateY = Self.lerp(from, to, progress)
            case .rotation(let from, let to):
                values.rotation = Self.lerp(from, to, progress)
            }
        }
        return values
    }

    /// Property 종류에 해당하는 지금 값입니다.
    func value(of kind: MotionProperty.Kind) -> Double {
        switch kind {
        case .opacity:
            opacity
        case .scale:
            scale
        case .translateX:
            translateX
        case .translateY:
            translateY
        case .rotation:
            rotation
        }
    }

    /// 투명도는 그대로 두고, 배율 · 위치 같은 움직임 값만 `other`의 값으로 바꾼 결과입니다.
    ///
    /// 동작 줄이기(Reduce Motion)에서 움직임을 끝값으로 고정할 때 씁니다.
    package func replacingMovement(with other: MotionValues) -> MotionValues {
        var values = other
        values.opacity = opacity
        return values
    }

    private static func lerp(_ from: Double, _ to: Double, _ progress: Double) -> Double {
        // progress가 정확히 1이면 끝값을 그대로 돌려줘 부동소수 오차가 끝 상태에 남지 않게 합니다.
        progress == 1 ? to : from + (to - from) * progress
    }

    private mutating func applyStartValue(of property: MotionProperty) {
        switch property {
        case .opacity(let from, _):
            opacity = from
        case .scale(let from, _):
            scale = from
        case .translateX(let from, _):
            translateX = from
        case .translateY(let from, _):
            translateY = from
        case .rotation(let from, _):
            rotation = from
        }
    }

    private mutating func applyEndValue(of property: MotionProperty) {
        switch property {
        case .opacity(_, let to):
            opacity = to
        case .scale(_, let to):
            scale = to
        case .translateX(_, let to):
            translateX = to
        case .translateY(_, let to):
            translateY = to
        case .rotation(_, let to):
            rotation = to
        }
    }
}
