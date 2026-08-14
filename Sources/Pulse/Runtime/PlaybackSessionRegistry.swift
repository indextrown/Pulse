/// Playback Session을 만들거나 Lease를 획득할 수 없는 이유입니다.
enum PlaybackSessionRegistryError: Error, Equatable {
    case emptyTargetSet
    case sessionNotFound(PlaybackSessionID)
}

/// Playback Session과 Target Lease를 하나의 MainActor 경계에서 관리합니다.
@MainActor
final class PlaybackSessionRegistry {
    private var sessionsByID: [PlaybackSessionID: PlaybackSession] = [:]
    private var nextGeneration: UInt64 = 0

    var activeSessionCount: Int {
        sessionsByID.count
    }

    /// 현재 Session이 소유한 Target Lease의 합계입니다.
    var activeLeaseCount: Int {
        sessionsByID.values.reduce(into: 0) { count, session in
            count += session.activeTargetIDs.count
        }
    }

    /// Presentation 준비를 기다리는 시작 Task의 합계입니다.
    var activeStartupTaskCount: Int {
        sessionsByID.values.reduce(into: 0) { count, session in
            count += session.activeStartupTaskCount
        }
    }

    /// 현재 Session이 보관 중인 Scheduler Task의 합계입니다.
    var activeSchedulerTaskCount: Int {
        sessionsByID.values.reduce(into: 0) { count, session in
            count += session.activeSchedulerTaskCount
        }
    }

    /// Plan의 모든 Target Lease를 원자적으로 획득하고 새 Session을 등록합니다.
    func register(
        plan: CompiledPlaybackPlan,
        bindings: ResolvedBindings
    ) throws -> PlaybackSession {
        guard !plan.targetIDs.isEmpty else {
            throw PlaybackSessionRegistryError.emptyTargetSet
        }

        let stores = try bindings.materializeStores(for: plan.targetIDs)
        let generation = makeGeneration()
        let session = PlaybackSession(
            id: PlaybackSessionID(),
            generation: generation,
            plan: plan,
            bindings: bindings
        )

        try session.transition(to: .waitingForBindings)
        try session.transition(to: .primingTargets)

        var leases: [TargetLease] = []
        var previousLeases: [TargetLease] = []
        leases.reserveCapacity(stores.count)
        previousLeases.reserveCapacity(stores.count)

        for targetID in stores.keys.sorted(by: Self.sortTargetIDs) {
            guard let store = stores[targetID] else {
                continue
            }

            if let activeLease = store.activeLease {
                previousLeases.append(activeLease)
            }

            leases.append(
                TargetLease(
                    targetID: targetID,
                    sessionID: session.id,
                    generation: generation
                )
            )
        }

        sessionsByID[session.id] = session

        for lease in leases {
            guard let store = stores[lease.targetID] else {
                continue
            }

            session.installLease(lease)
            store.assignLease(lease)
        }

        for previousLease in previousLeases {
            revoke(previousLease)
        }

        return session
    }

    func session(for id: PlaybackSessionID) -> PlaybackSession? {
        sessionsByID[id]
    }

    /// Session과 Generation이 현재 Registry에서 유효한지 확인합니다.
    func isValid(sessionID: PlaybackSessionID, generation: UInt64) -> Bool {
        guard let session = sessionsByID[sessionID] else {
            return false
        }

        return session.generation == generation
            && !session.state.isTerminal
            && session.hasActiveTargets
    }

    /// Renderer가 Target 값을 쓰기 직전에 Lease 소유권을 확인합니다.
    func canWrite(using lease: TargetLease) -> Bool {
        guard let session = sessionsByID[lease.sessionID],
              session.lease(for: lease.targetID) == lease,
              let store = session.bindings.store(for: lease.targetID) else {
            return false
        }

        return store.activeLease == lease
    }

    /// Target 하나의 Lease만 취소하고 다른 Target은 계속 유지합니다.
    func cancelTarget(using lease: TargetLease) {
        guard let session = sessionsByID[lease.sessionID],
              session.removeLease(ifMatching: lease) else {
            return
        }

        session.bindings.store(for: lease.targetID)?
            .releaseLease(ifMatching: lease)

        guard !session.hasActiveTargets else {
            return
        }

        terminateCancelled(session)
    }

    /// Store의 현재 Lease를 기준으로 Target 하나를 취소합니다.
    func cancelTarget(_ store: any PlaybackTargetStore) {
        guard let lease = store.activeLease else {
            return
        }

        cancelTarget(using: lease)
    }

    /// Session 전체를 취소하고 자신이 가진 Lease만 조건부로 해제합니다.
    func cancel(sessionID: PlaybackSessionID) {
        guard let session = sessionsByID[sessionID] else {
            return
        }

        terminateCancelled(session)
    }

    /// Scheduler가 정상 종료한 Session과 Lease를 정리합니다.
    func finish(sessionID: PlaybackSessionID) throws {
        guard let session = sessionsByID[sessionID] else {
            throw PlaybackSessionRegistryError.sessionNotFound(sessionID)
        }

        try session.finish()
        releaseLeases(ownedBy: session)
        sessionsByID.removeValue(forKey: sessionID)
    }

    /// 실패한 Session과 Lease를 정리합니다.
    func fail(sessionID: PlaybackSessionID) {
        guard let session = sessionsByID.removeValue(forKey: sessionID) else {
            return
        }

        releaseLeases(ownedBy: session)
        session.fail()
    }

    /// 해제된 Target을 실행 대상에서 제거하고 Target이 없으면 Session을 취소합니다.
    func removeReleasedTargets(sessionID: PlaybackSessionID) {
        guard let session = sessionsByID[sessionID] else {
            return
        }

        for lease in session.leasesSnapshot() {
            guard session.bindings.store(for: lease.targetID) == nil else {
                continue
            }

            session.removeLease(ifMatching: lease)
        }

        guard !session.hasActiveTargets else {
            return
        }

        terminateCancelled(session)
    }

    private func revoke(_ lease: TargetLease) {
        guard let previousSession = sessionsByID[lease.sessionID],
              previousSession.removeLease(ifMatching: lease) else {
            return
        }

        guard !previousSession.hasActiveTargets else {
            return
        }

        terminateCancelled(previousSession)
    }

    private func terminateCancelled(_ session: PlaybackSession) {
        sessionsByID.removeValue(forKey: session.id)
        releaseLeases(ownedBy: session)
        session.cancel()
    }

    private func releaseLeases(ownedBy session: PlaybackSession) {
        for lease in session.leasesSnapshot() {
            session.bindings.store(for: lease.targetID)?
                .releaseLease(ifMatching: lease)
            session.removeLease(ifMatching: lease)
        }
    }

    private func makeGeneration() -> UInt64 {
        precondition(nextGeneration < .max, "Playback generation exhausted.")
        nextGeneration += 1
        return nextGeneration
    }

    private static func sortTargetIDs(_ lhs: TargetID, _ rhs: TargetID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
