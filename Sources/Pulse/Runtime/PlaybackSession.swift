/// Runtime V2 Playback Session의 생명주기 상태입니다.
enum PlaybackSessionState: Equatable {
    case created
    case waitingForBindings
    case primingTargets
    case waitingForPresentation
    case scheduled
    case running
    case finished
    case cancelled
    case failed

    var isTerminal: Bool {
        switch self {
        case .finished, .cancelled, .failed:
            true
        case .created,
             .waitingForBindings,
             .primingTargets,
             .waitingForPresentation,
             .scheduled,
             .running:
            false
        }
    }
}

/// 허용되지 않은 Playback Session 상태 전이입니다.
struct PlaybackSessionTransitionError: Error, Equatable {
    let from: PlaybackSessionState
    let to: PlaybackSessionState
}

/// Session이 Scheduler 구현에 요구하는 취소 계약입니다.
@MainActor
protocol PlaybackSchedulingHandle: AnyObject {
    var activeTaskCount: Int { get }
    func cancel()
}

extension PlaybackSchedulerHandle: PlaybackSchedulingHandle {}

/// 하나의 불변 Plan과 Target Lease 집합의 생명주기를 관리합니다.
@MainActor
final class PlaybackSession {
    let id: PlaybackSessionID
    let generation: UInt64
    let plan: CompiledPlaybackPlan
    let bindings: ResolvedBindings

    private(set) var state = PlaybackSessionState.created
    private var leasesByTargetID: [TargetID: TargetLease] = [:]
    private var startupTask: Task<Void, Never>?
    private var schedulerHandle: (any PlaybackSchedulingHandle)?

    init(
        id: PlaybackSessionID,
        generation: UInt64,
        plan: CompiledPlaybackPlan,
        bindings: ResolvedBindings
    ) {
        self.id = id
        self.generation = generation
        self.plan = plan
        self.bindings = bindings
    }

    var activeTargetIDs: Set<TargetID> {
        Set(leasesByTargetID.keys)
    }

    var hasActiveTargets: Bool {
        !leasesByTargetID.isEmpty
    }

    /// Presentation 준비를 기다리는 시작 Task가 남아 있는지 반환합니다.
    var activeStartupTaskCount: Int {
        startupTask == nil ? 0 : 1
    }

    /// Session이 보관 중인 Scheduler Task 수를 반환합니다.
    var activeSchedulerTaskCount: Int {
        schedulerHandle?.activeTaskCount ?? 0
    }

    func lease(for targetID: TargetID) -> TargetLease? {
        leasesByTargetID[targetID]
    }

    func leasesSnapshot() -> [TargetLease] {
        leasesByTargetID.values.sorted {
            $0.targetID.rawValue < $1.targetID.rawValue
        }
    }

    func installLease(_ lease: TargetLease) {
        precondition(lease.sessionID == id)
        precondition(lease.generation == generation)
        precondition(leasesByTargetID[lease.targetID] == nil)
        leasesByTargetID[lease.targetID] = lease
    }

    @discardableResult
    func removeLease(ifMatching lease: TargetLease) -> Bool {
        guard leasesByTargetID[lease.targetID] == lease else {
            return false
        }

        leasesByTargetID.removeValue(forKey: lease.targetID)
        return true
    }

    func attachSchedulerHandle(_ handle: any PlaybackSchedulingHandle) {
        precondition(!state.isTerminal)
        precondition(schedulerHandle == nil)
        schedulerHandle = handle
    }

    /// Presentation 준비를 기다리는 시작 Task를 정확히 한 번 보관합니다.
    func attachStartupTask(_ task: Task<Void, Never>) {
        precondition(!state.isTerminal)
        precondition(startupTask == nil)
        startupTask = task
    }

    /// Scheduler로 실행 소유권을 넘긴 뒤 시작 Task 참조를 해제합니다.
    func startupDidFinish() {
        startupTask = nil
    }

    func transition(to newState: PlaybackSessionState) throws {
        guard state != newState else {
            return
        }

        guard Self.canTransition(from: state, to: newState) else {
            throw PlaybackSessionTransitionError(from: state, to: newState)
        }

        state = newState
    }

    func cancel() {
        guard !state.isTerminal else {
            return
        }

        state = .cancelled
        startupTask?.cancel()
        startupTask = nil
        schedulerHandle?.cancel()
        schedulerHandle = nil
    }

    func finish() throws {
        try transition(to: .finished)
        startupTask = nil
        schedulerHandle = nil
    }

    func fail() {
        guard !state.isTerminal else {
            return
        }

        state = .failed
        startupTask?.cancel()
        startupTask = nil
        schedulerHandle?.cancel()
        schedulerHandle = nil
    }

    private static func canTransition(
        from: PlaybackSessionState,
        to: PlaybackSessionState
    ) -> Bool {
        if to == .cancelled || to == .failed {
            return !from.isTerminal
        }

        return switch (from, to) {
        case (.created, .waitingForBindings),
             (.waitingForBindings, .primingTargets),
             (.primingTargets, .waitingForPresentation),
             (.primingTargets, .scheduled),
             (.waitingForPresentation, .scheduled),
             (.scheduled, .running),
             (.scheduled, .finished),
             (.running, .finished):
            true
        default:
            false
        }
    }
}
