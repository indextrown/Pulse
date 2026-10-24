import Foundation

/// Timeline 안에서 Pulse를 배치하는 시간 관계입니다.
public enum TimelineGroupKind: Sendable, Hashable {
    /// 앞 요소가 끝난 뒤 다음 요소를 시작합니다.
    case serial

    /// 모든 요소를 같은 시점에 시작합니다.
    case parallel

    /// 각 요소의 시작 시점을 일정한 간격으로 늦춥니다.
    case stagger
}

/// Timeline을 구성하는 Pulse 또는 시간 관계 묶음입니다.
public indirect enum TimelineNode: Sendable, Hashable {
    /// 하나의 Target에 적용할 Pulse입니다.
    case pulse(Pulse)

    /// 자식 요소를 선언한 순서대로 배치합니다.
    case serial([TimelineNode])

    /// 자식 요소를 같은 시점에 배치합니다.
    case parallel([TimelineNode])

    /// 자식 요소의 시작 시점을 일정한 간격으로 배치합니다.
    case stagger(interval: TimeInterval, [TimelineNode])
}

/// Timeline에 포함할 Pulse와 시간 관계 묶음을 선언한 순서대로 모읍니다.
@resultBuilder
public enum TimelineBuilder {
    /// 하나의 Pulse를 Timeline 구성 요소로 변환합니다.
    public static func buildExpression(_ expression: Pulse) -> [TimelineNode] {
        [.pulse(expression)]
    }

    /// 중첩된 시간 관계 묶음을 Timeline 구성 요소로 유지합니다.
    public static func buildExpression(_ expression: TimelineNode) -> [TimelineNode] {
        [expression]
    }

    /// Builder에 선언한 Timeline 구성 요소를 하나의 배열로 합칩니다.
    public static func buildBlock(_ components: [TimelineNode]...) -> [TimelineNode] {
        components.flatMap { $0 }
    }
}

/// 자식 요소를 선언한 순서대로 배치합니다.
///
/// - Parameter content: 순서대로 배치할 Timeline 요소입니다.
/// - Returns: 앞 요소가 끝난 뒤 다음 요소를 시작하는 시간 관계 묶음입니다.
public func serial(
    @TimelineBuilder _ content: () -> [TimelineNode]
) -> TimelineNode {
    .serial(content())
}

/// 자식 요소를 같은 시점에 배치합니다.
///
/// - Parameter content: 같은 시점에 시작할 Timeline 요소입니다.
/// - Returns: 모든 자식 요소를 동시에 시작하는 시간 관계 묶음입니다.
public func parallel(
    @TimelineBuilder _ content: () -> [TimelineNode]
) -> TimelineNode {
    .parallel(content())
}

/// 자식 요소의 시작 시점을 일정한 간격으로 배치합니다.
///
/// - Parameters:
///   - interval: 인접한 두 요소의 시작 시점 사이 간격입니다.
///   - content: 간격을 적용할 Timeline 요소입니다.
/// - Returns: 각 자식 요소의 시작 시점을 일정한 간격으로 늦추는 시간 관계 묶음입니다.
public func stagger(
    interval: TimeInterval,
    @TimelineBuilder _ content: () -> [TimelineNode]
) -> TimelineNode {
    .stagger(interval: interval, content())
}

/// 여러 Pulse의 시간 관계를 플랫폼과 독립적으로 설명합니다.
///
/// Timeline의 최상위 요소는 선언한 순서대로 배치됩니다. `serial`, `parallel`,
/// `stagger(interval:)`를 중첩해 더 구체적인 시간 관계를 만들 수 있습니다.
public struct Timeline: Sendable, Hashable {
    /// 최상위 Timeline 요소입니다.
    public let nodes: [TimelineNode]

    /// 선언한 시간 관계를 보존하는 Timeline을 만듭니다.
    public init(
        @TimelineBuilder content: () -> [TimelineNode]
    ) {
        self.nodes = content()
    }
}
