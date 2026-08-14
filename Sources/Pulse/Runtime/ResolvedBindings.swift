/// 검증을 통과한 Plan Target과 weak Store 참조의 불변 인덱스입니다.
@MainActor
struct ResolvedBindings {
    private let storesByTargetID: [TargetID: PlaybackTargetStoreReference]

    init(storesByTargetID: [TargetID: PlaybackTargetStoreReference]) {
        self.storesByTargetID = storesByTargetID
    }

    var targetIDs: Set<TargetID> {
        Set(storesByTargetID.keys)
    }

    func store(for targetID: TargetID) -> (any PlaybackTargetStore)? {
        storesByTargetID[targetID]?.store
    }

    /// 원자적 Lease 획득 전에 모든 Store가 아직 살아 있는지 다시 확인합니다.
    func materializeStores(
        for requiredTargetIDs: Set<TargetID>
    ) throws -> [TargetID: any PlaybackTargetStore] {
        var stores: [TargetID: any PlaybackTargetStore] = [:]
        stores.reserveCapacity(requiredTargetIDs.count)

        for targetID in requiredTargetIDs.sorted(by: Self.sortTargetIDs) {
            guard let reference = storesByTargetID[targetID] else {
                throw TargetBindingResolutionError.missingBinding(targetID)
            }

            guard let store = reference.store else {
                throw TargetBindingResolutionError.releasedTarget(targetID)
            }

            guard store.id == targetID else {
                throw TargetBindingResolutionError.targetIDMismatch(
                    binding: targetID,
                    store: store.id
                )
            }

            stores[targetID] = store
        }

        return stores
    }

    private static func sortTargetIDs(_ lhs: TargetID, _ rhs: TargetID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
