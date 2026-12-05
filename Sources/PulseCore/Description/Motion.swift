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

    /// 함께 바꿀 Property를 나열해 Motion을 만듭니다.
    ///
    /// 배열을 받는 init과 같은 값을 만듭니다. 코드에서 Property를 직접 쓸 때는 이 형태를,
    /// 데이터에서 만든 배열을 넘길 때는 `init(properties:easing:duration:delay:)`를 씁니다.
    ///
    /// ```swift
    /// Motion(.opacity(from: 0, to: 1), .translateY(from: 16, to: 0), easing: .spring(.basic))
    /// ```
    ///
    /// - Parameters:
    ///   - properties: 같은 시간 구간에 함께 변경할 Property입니다.
    ///   - easing: Property 변화에 적용할 시간 진행 방식입니다.
    ///   - duration: Delay를 제외한 재생 시간입니다. Spring Motion은 `nil`일 때 Token의
    ///     기본 재생 시간을 사용합니다.
    ///   - delay: 재생 시작 전 대기 시간입니다. 기본값은 `0`입니다.
    public init(
        _ properties: MotionProperty...,
        easing: Easing,
        duration: TimeInterval? = nil,
        delay: TimeInterval = 0
    ) {
        self.init(properties: properties, easing: easing, duration: duration, delay: delay)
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

    /// Property에 쓴 Variable 이름입니다.
    public var variableNames: Set<String> {
        properties.reduce(into: []) { $0.formUnion($1.variableNames) }
    }

    /// `variables`에 이름이 있는 Variable을 숫자로 바꾼 Motion입니다. 없는 이름은 그대로 둡니다.
    public func resolving(_ variables: [String: Double]) -> Motion {
        Motion(
            properties: properties.map { $0.resolving(variables) },
            easing: easing,
            duration: duration,
            delay: delay
        )
    }
}

/// Motion Property의 시작값이나 끝값입니다.
///
/// 숫자(`constant`)이거나, 재생할 때 실제 숫자로 바꾸는 Variable 이름(`variable`)입니다.
/// Variable은 화면 크기, 사용자 입력, 디자인 도구에서 조정한 값처럼 선언할 때 모르는 값을
/// Motion에 넣는 통로입니다.
///
/// ```swift
/// Motion(.scale(from: 1, to: .variable("selectedScale")), easing: .spring(.quick))
/// ```
public enum MotionValue: Sendable, Hashable {
    /// 정해진 숫자입니다.
    case constant(Double)

    /// 재생할 때 `resolving(_:)`이나 `play(variables:)`로 넘긴 값으로 바뀌는 이름입니다.
    case variable(String)

    /// 숫자면 그 값이고, Variable이면 `nil`입니다.
    public var constantValue: Double? {
        guard case .constant(let value) = self else {
            return nil
        }
        return value
    }

    /// Variable이면 그 이름이고, 숫자면 `nil`입니다.
    public var variableName: String? {
        guard case .variable(let name) = self else {
            return nil
        }
        return name
    }

    /// `variables`에 이름이 있는 Variable을 숫자로 바꾼 값입니다. 없는 이름은 그대로 둡니다.
    public func resolving(_ variables: [String: Double]) -> MotionValue {
        guard case .variable(let name) = self, let value = variables[name] else {
            return self
        }
        return .constant(value)
    }
}

/// Motion이 바꾸는 UI 값 하나의 종류와 시작값 · 끝값입니다.
///
/// `.opacity(from: 0, to: 1)`처럼 종류 이름의 정적 함수로 만듭니다. 시작값이나 끝값에
/// `.variable("이름")`을 쓰면 재생할 때 값을 정합니다.
public struct MotionProperty: Sendable, Hashable {
    /// MotionProperty가 변경하는 값의 종류입니다. `rawValue`는 Pulse Spec의 키입니다.
    public enum Kind: String, CaseIterable, Sendable, Hashable {
        /// 투명도 값입니다.
        case opacity

        /// 배율 값입니다.
        case scale

        /// 가로 위치 이동값입니다.
        case translateX

        /// 세로 위치 이동값입니다.
        case translateY

        /// 회전 각도(도)입니다. 양수는 시계 방향입니다.
        case rotation
    }

    /// 바꾸는 값의 종류입니다.
    public let kind: Kind

    /// 시작값입니다.
    public let from: MotionValue

    /// 끝값입니다.
    public let to: MotionValue

    /// 종류와 시작값 · 끝값으로 Property를 만듭니다.
    public init(_ kind: Kind, from: MotionValue, to: MotionValue) {
        self.kind = kind
        self.from = from
        self.to = to
    }

    /// 시작값과 끝값을 바꾼 Property입니다.
    public var reversed: MotionProperty {
        MotionProperty(kind, from: to, to: from)
    }

    /// 시작값과 끝값에 쓴 Variable 이름입니다.
    public var variableNames: Set<String> {
        Set([from.variableName, to.variableName].compactMap { $0 })
    }

    /// `variables`에 이름이 있는 Variable을 숫자로 바꾼 Property입니다.
    public func resolving(_ variables: [String: Double]) -> MotionProperty {
        MotionProperty(kind, from: from.resolving(variables), to: to.resolving(variables))
    }

    /// 숫자로 정해진 시작값입니다. Validator를 통과한 Property에서만 씁니다.
    var fromValue: Double {
        from.constantValue ?? .nan
    }

    /// 숫자로 정해진 끝값입니다. Validator를 통과한 Property에서만 씁니다.
    var toValue: Double {
        to.constantValue ?? .nan
    }

    /// 투명도를 `from`에서 `to`로 바꿉니다.
    public static func opacity(from: Double, to: Double) -> MotionProperty {
        MotionProperty(.opacity, from: .constant(from), to: .constant(to))
    }

    /// 투명도를 `from`에서 `to`로 바꿉니다. 값 하나 이상이 Variable입니다.
    public static func opacity(from: MotionValue, to: MotionValue) -> MotionProperty {
        MotionProperty(.opacity, from: from, to: to)
    }

    /// 투명도를 `from`에서 Variable `to`로 바꿉니다.
    public static func opacity(from: Double, to: MotionValue) -> MotionProperty {
        MotionProperty(.opacity, from: .constant(from), to: to)
    }

    /// 투명도를 Variable `from`에서 `to`로 바꿉니다.
    public static func opacity(from: MotionValue, to: Double) -> MotionProperty {
        MotionProperty(.opacity, from: from, to: .constant(to))
    }

    /// 배율을 `from`에서 `to`로 바꿉니다.
    public static func scale(from: Double, to: Double) -> MotionProperty {
        MotionProperty(.scale, from: .constant(from), to: .constant(to))
    }

    /// 배율을 `from`에서 `to`로 바꿉니다. 값 하나 이상이 Variable입니다.
    public static func scale(from: MotionValue, to: MotionValue) -> MotionProperty {
        MotionProperty(.scale, from: from, to: to)
    }

    /// 배율을 `from`에서 Variable `to`로 바꿉니다.
    public static func scale(from: Double, to: MotionValue) -> MotionProperty {
        MotionProperty(.scale, from: .constant(from), to: to)
    }

    /// 배율을 Variable `from`에서 `to`로 바꿉니다.
    public static func scale(from: MotionValue, to: Double) -> MotionProperty {
        MotionProperty(.scale, from: from, to: .constant(to))
    }

    /// 가로 위치를 `from`에서 `to`로 바꿉니다.
    public static func translateX(from: Double, to: Double) -> MotionProperty {
        MotionProperty(.translateX, from: .constant(from), to: .constant(to))
    }

    /// 가로 위치를 `from`에서 `to`로 바꿉니다. 값 하나 이상이 Variable입니다.
    public static func translateX(from: MotionValue, to: MotionValue) -> MotionProperty {
        MotionProperty(.translateX, from: from, to: to)
    }

    /// 가로 위치를 `from`에서 Variable `to`로 바꿉니다.
    public static func translateX(from: Double, to: MotionValue) -> MotionProperty {
        MotionProperty(.translateX, from: .constant(from), to: to)
    }

    /// 가로 위치를 Variable `from`에서 `to`로 바꿉니다.
    public static func translateX(from: MotionValue, to: Double) -> MotionProperty {
        MotionProperty(.translateX, from: from, to: .constant(to))
    }

    /// 세로 위치를 `from`에서 `to`로 바꿉니다.
    public static func translateY(from: Double, to: Double) -> MotionProperty {
        MotionProperty(.translateY, from: .constant(from), to: .constant(to))
    }

    /// 세로 위치를 `from`에서 `to`로 바꿉니다. 값 하나 이상이 Variable입니다.
    public static func translateY(from: MotionValue, to: MotionValue) -> MotionProperty {
        MotionProperty(.translateY, from: from, to: to)
    }

    /// 세로 위치를 `from`에서 Variable `to`로 바꿉니다.
    public static func translateY(from: Double, to: MotionValue) -> MotionProperty {
        MotionProperty(.translateY, from: .constant(from), to: to)
    }

    /// 세로 위치를 Variable `from`에서 `to`로 바꿉니다.
    public static func translateY(from: MotionValue, to: Double) -> MotionProperty {
        MotionProperty(.translateY, from: from, to: .constant(to))
    }

    /// 회전 각도(도)를 `from`에서 `to`로 바꿉니다.
    public static func rotation(from: Double, to: Double) -> MotionProperty {
        MotionProperty(.rotation, from: .constant(from), to: .constant(to))
    }

    /// 회전 각도(도)를 `from`에서 `to`로 바꿉니다. 값 하나 이상이 Variable입니다.
    public static func rotation(from: MotionValue, to: MotionValue) -> MotionProperty {
        MotionProperty(.rotation, from: from, to: to)
    }

    /// 회전 각도(도)를 `from`에서 Variable `to`로 바꿉니다.
    public static func rotation(from: Double, to: MotionValue) -> MotionProperty {
        MotionProperty(.rotation, from: .constant(from), to: to)
    }

    /// 회전 각도(도)를 Variable `from`에서 `to`로 바꿉니다.
    public static func rotation(from: MotionValue, to: Double) -> MotionProperty {
        MotionProperty(.rotation, from: from, to: .constant(to))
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
    mutating func applyStartValues(of motion: Motion) {
        for property in motion.properties {
            applyStartValue(of: property)
        }
    }

    /// Motion에 선언한 각 Property의 끝값을 적용합니다.
    mutating func applyEndValues(of motion: Motion) {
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
            values.set(property.kind, Self.lerp(property.fromValue, property.toValue, progress))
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
        set(property.kind, property.fromValue)
    }

    private mutating func applyEndValue(of property: MotionProperty) {
        set(property.kind, property.toValue)
    }

    private mutating func set(_ kind: MotionProperty.Kind, _ value: Double) {
        switch kind {
        case .opacity:
            opacity = value
        case .scale:
            scale = value
        case .translateX:
            translateX = value
        case .translateY:
            translateY = value
        case .rotation:
            rotation = value
        }
    }
}
