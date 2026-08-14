/// Runtime V2가 Target의 재생 소유권을 다루기 위해 필요한 Store 계약입니다.
@MainActor
protocol PlaybackTargetStore: AnyObject {
    var id: TargetID { get }
    var activeLease: TargetLease? { get }

    func assignLease(_ lease: TargetLease)

    @discardableResult
    func releaseLease(ifMatching lease: TargetLease) -> Bool
}

/// View 생명주기를 연장하지 않고 Target Store를 참조합니다.
@MainActor
final class PlaybackTargetStoreReference {
    private(set) weak var store: (any PlaybackTargetStore)?

    init(store: (any PlaybackTargetStore)?) {
        self.store = store
    }
}

/// DSL의 TargetID와 재생 요청 시점의 weak Target Store 연결을 보존합니다.
@MainActor
struct TargetBindingSnapshot {
    @MainActor
    struct Entry {
        let targetID: TargetID
        let storeReference: PlaybackTargetStoreReference

        init(
            targetID: TargetID,
            store: (any PlaybackTargetStore)?
        ) {
            self.targetID = targetID
            self.storeReference = PlaybackTargetStoreReference(store: store)
        }
    }

    let entries: [Entry]

    init(entries: [Entry]) {
        self.entries = entries
    }

    init(pulse: Pulse) {
        guard pulse.hasPlaybackTarget else {
            self.entries = []
            return
        }

        self.entries = [
            Entry(
                targetID: pulse.target,
                store: pulse.resolvedPlaybackTarget as? any PlaybackTargetStore
            ),
        ]
    }

    init(timeline: Timeline) {
        self.entries = timeline.nodes.flatMap(Self.entries(in:))
    }

    private static func entries(in node: TimelineNode) -> [Entry] {
        switch node {
        case .pulse(let pulse):
            TargetBindingSnapshot(pulse: pulse).entries
        case .serial(let nodes),
             .parallel(let nodes),
             .stagger(_, let nodes):
            nodes.flatMap(entries(in:))
        }
    }
}
