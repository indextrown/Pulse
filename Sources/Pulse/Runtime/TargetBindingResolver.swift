/// Playback Plan의 TargetID를 실제 Store와 연결할 수 없는 이유입니다.
enum TargetBindingResolutionError: Error, Equatable {
    case missingBinding(TargetID)
    case releasedTarget(TargetID)
    case targetIDMismatch(binding: TargetID, store: TargetID)
    case ambiguousBinding(TargetID)
}

/// Compiler 결과와 Target 객체 연결을 분리해 MainActor에서 검증합니다.
@MainActor
struct TargetBindingResolver {
    func resolve(
        plan: CompiledPlaybackPlan,
        snapshot: TargetBindingSnapshot
    ) throws -> ResolvedBindings {
        var candidatesByTargetID: [TargetID: [TargetBindingSnapshot.Entry]] = [:]
        candidatesByTargetID.reserveCapacity(plan.targetIDs.count)

        for entry in snapshot.entries where plan.targetIDs.contains(entry.targetID) {
            candidatesByTargetID[entry.targetID, default: []].append(entry)
        }

        var resolved: [TargetID: PlaybackTargetStoreReference] = [:]
        resolved.reserveCapacity(plan.targetIDs.count)

        for targetID in plan.targetIDs.sorted(by: Self.sortTargetIDs) {
            let candidates = candidatesByTargetID[targetID] ?? []

            guard !candidates.isEmpty else {
                throw TargetBindingResolutionError.missingBinding(targetID)
            }

            var resolvedStoreID: ObjectIdentifier?
            var resolvedReference: PlaybackTargetStoreReference?

            for candidate in candidates {
                guard let store = candidate.storeReference.store else {
                    throw TargetBindingResolutionError.releasedTarget(targetID)
                }

                guard store.id == targetID else {
                    throw TargetBindingResolutionError.targetIDMismatch(
                        binding: targetID,
                        store: store.id
                    )
                }

                let storeID = ObjectIdentifier(store)

                if let resolvedStoreID, resolvedStoreID != storeID {
                    throw TargetBindingResolutionError.ambiguousBinding(targetID)
                }

                resolvedStoreID = storeID
                resolvedReference = candidate.storeReference
            }

            guard let resolvedReference else {
                throw TargetBindingResolutionError.missingBinding(targetID)
            }

            resolved[targetID] = resolvedReference
        }

        return ResolvedBindings(storesByTargetID: resolved)
    }

    private static func sortTargetIDs(_ lhs: TargetID, _ rhs: TargetID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
