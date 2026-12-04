import Foundation

/// Target 연결과 재생 Closure를 제거하고 Pulse 선언 값만 보존한 Compiler 입력입니다.
package struct PulseDefinitionSnapshot: Equatable {
    let targetID: TargetID
    let motions: [Motion]
    let haptics: [PulseHaptic]
    let playCount: PlayCount
    let direction: PlayDirection
    package let interruption: InterruptionPolicy

    init(_ pulse: Pulse) {
        self.targetID = pulse.target
        self.motions = pulse.motions
        self.haptics = pulse.haptics
        self.playCount = pulse.playCount
        self.direction = pulse.direction
        self.interruption = pulse.interruption
    }
}

/// Target 객체를 참조하지 않고 Timeline의 시간 관계만 보존한 Compiler 입력입니다.
package indirect enum TimelineDefinitionSnapshot: Equatable {
    case pulse(PulseDefinitionSnapshot)
    case serial([TimelineDefinitionSnapshot])
    case parallel([TimelineDefinitionSnapshot])
    case stagger(interval: TimeInterval, [TimelineDefinitionSnapshot])

    init(_ node: TimelineNode) {
        switch node {
        case .pulse(let pulse):
            self = .pulse(PulseDefinitionSnapshot(pulse))
        case .serial(let nodes):
            self = .serial(nodes.map(Self.init))
        case .parallel(let nodes):
            self = .parallel(nodes.map(Self.init))
        case .stagger(let interval, let nodes):
            self = .stagger(interval: interval, nodes.map(Self.init))
        }
    }
}

/// Pulse와 Timeline을 같은 Compiler 경로로 전달하는 Target 독립적인 선언 값입니다.
package enum PlaybackDefinitionSnapshot: Equatable {
    case pulse(PulseDefinitionSnapshot)
    case timeline(TimelineDefinitionSnapshot)

    package init(pulse: Pulse) {
        self = .pulse(PulseDefinitionSnapshot(pulse))
    }

    package init(timeline: Timeline) {
        self = .timeline(
            .serial(timeline.nodes.map(TimelineDefinitionSnapshot.init))
        )
    }

    /// `InterruptionPolicy.ignore`로 선언한 Pulse의 Target입니다. 이 중 하나라도 재생 중이면
    /// Adapter는 새 재생을 시작하지 않습니다.
    package var ignoringTargets: Set<TargetID> {
        switch self {
        case .pulse(let pulse):
            pulse.interruption == .ignore ? [pulse.targetID] : []
        case .timeline(let node):
            node.ignoringTargets
        }
    }
}

private extension TimelineDefinitionSnapshot {
    var ignoringTargets: Set<TargetID> {
        switch self {
        case .pulse(let pulse):
            pulse.interruption == .ignore ? [pulse.targetID] : []
        case .serial(let nodes), .parallel(let nodes), .stagger(_, let nodes):
            nodes.reduce(into: Set<TargetID>()) { $0.formUnion($1.ignoringTargets) }
        }
    }
}
