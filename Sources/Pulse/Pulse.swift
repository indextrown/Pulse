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

/// 하나의 대상에 순서대로 적용할 Motion 묶음입니다.
///
/// `Pulse`는 재생할 대상과 Motion의 선언 순서를 보존합니다. 실제 재생은 이후
/// 플랫폼별 Renderer가 담당합니다.
public struct Pulse: Hashable {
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
}
