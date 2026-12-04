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

/// 하나의 대상에 순서대로 적용할 Motion 묶음입니다.
///
/// `Pulse`는 재생할 대상과 Motion의 선언 순서를 보존하는 값입니다. 플랫폼 Adapter는
/// 같은 `TargetID`로 마운트된 대상을 찾아 재생합니다.
public struct Pulse: Sendable, Hashable {
    /// Motion을 적용할 대상의 식별자입니다.
    public let target: TargetID

    /// 선언한 순서대로 재생할 Motion 목록입니다.
    public let motions: [Motion]

    /// 새로운 Pulse를 만듭니다.
    ///
    /// - Parameters:
    ///   - target: Motion을 적용할 대상의 식별자입니다.
    ///   - motions: 선언 순서대로 재생할 Motion 목록입니다.
    public init(target: TargetID, motions: [Motion]) {
        self.target = target
        self.motions = motions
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
}
