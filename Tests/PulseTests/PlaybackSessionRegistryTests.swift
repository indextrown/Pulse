import Testing
@testable import Pulse

struct PlaybackSessionRegistryTests {
    @Test("여러 Target Lease를 하나의 Session에 모두 할당한다")
    @MainActor
    func registrationAcquiresEveryLeaseAtomically() throws {
        let first = TestPlaybackTargetStore(id: "first")
        let second = TestPlaybackTargetStore(id: "second")
        let plan = try makePlan(targetIDs: ["first", "second"])
        let bindings = try resolve(plan: plan, stores: [first, second])
        let registry = PlaybackSessionRegistry()

        let session = try registry.register(plan: plan, bindings: bindings)

        #expect(session.state == .primingTargets)
        #expect(session.activeTargetIDs == [first.id, second.id])
        #expect(first.activeLease?.sessionID == session.id)
        #expect(second.activeLease?.sessionID == session.id)
        #expect(first.activeLease?.generation == session.generation)
        #expect(second.activeLease?.generation == session.generation)
        #expect(registry.activeSessionCount == 1)
    }

    @Test("Lease 획득 직전 Target이 해제되면 어떤 Store도 변경하지 않는다")
    @MainActor
    func releasedBindingPreventsPartialLeaseAcquisition() throws {
        let first = TestPlaybackTargetStore(id: "first")
        var second: TestPlaybackTargetStore? = TestPlaybackTargetStore(id: "second")
        let plan = try makePlan(targetIDs: ["first", "second"])
        let bindings = ResolvedBindings(
            storesByTargetID: [
                first.id: PlaybackTargetStoreReference(store: first),
                second!.id: PlaybackTargetStoreReference(store: second),
            ]
        )
        let registry = PlaybackSessionRegistry()

        second = nil

        #expect(throws: TargetBindingResolutionError.releasedTarget(
            TargetID("second")
        )) {
            try registry.register(plan: plan, bindings: bindings)
        }
        #expect(first.activeLease == nil)
        #expect(registry.activeSessionCount == 0)
    }

    @Test("Replay는 새 Generation으로 Lease를 가져오고 이전 Session을 취소한다")
    @MainActor
    func replayRevokesPreviousSessionLease() throws {
        let store = TestPlaybackTargetStore(id: "hero")
        let plan = try makePlan(targetIDs: ["hero"])
        let bindings = try resolve(plan: plan, stores: [store])
        let registry = PlaybackSessionRegistry()
        let previous = try registry.register(plan: plan, bindings: bindings)
        let previousLease = try #require(store.activeLease)

        let latest = try registry.register(plan: plan, bindings: bindings)
        let latestLease = try #require(store.activeLease)

        #expect(previous.id != latest.id)
        #expect(previous.generation < latest.generation)
        #expect(previous.state == .cancelled)
        #expect(registry.session(for: previous.id) == nil)
        #expect(registry.session(for: latest.id) === latest)
        #expect(!registry.canWrite(using: previousLease))
        #expect(registry.canWrite(using: latestLease))
    }

    @Test("Replay가 일부 Target만 가져가면 이전 Session의 나머지 Lease는 유지한다")
    @MainActor
    func partialReplayKeepsUnclaimedTargetInPreviousSession() throws {
        let first = TestPlaybackTargetStore(id: "first")
        let second = TestPlaybackTargetStore(id: "second")
        let previousPlan = try makePlan(targetIDs: ["first", "second"])
        let previousBindings = try resolve(
            plan: previousPlan,
            stores: [first, second]
        )
        let latestPlan = try makePlan(targetIDs: ["first"])
        let latestBindings = try resolve(plan: latestPlan, stores: [first])
        let registry = PlaybackSessionRegistry()
        let previous = try registry.register(
            plan: previousPlan,
            bindings: previousBindings
        )
        let previousSecondLease = try #require(second.activeLease)

        let latest = try registry.register(
            plan: latestPlan,
            bindings: latestBindings
        )
        let latestFirstLease = try #require(first.activeLease)

        #expect(previous.activeTargetIDs == [second.id])
        #expect(previous.state == .primingTargets)
        #expect(latest.activeTargetIDs == [first.id])
        #expect(registry.canWrite(using: previousSecondLease))
        #expect(registry.canWrite(using: latestFirstLease))
        #expect(registry.activeSessionCount == 2)
    }

    @Test("이전 Session 정리는 Replay가 발급한 새 Lease를 지우지 않는다")
    @MainActor
    func staleCancellationDoesNotReleaseLatestLease() throws {
        let store = TestPlaybackTargetStore(id: "hero")
        let plan = try makePlan(targetIDs: ["hero"])
        let bindings = try resolve(plan: plan, stores: [store])
        let registry = PlaybackSessionRegistry()
        _ = try registry.register(plan: plan, bindings: bindings)
        let staleLease = try #require(store.activeLease)
        let latest = try registry.register(plan: plan, bindings: bindings)
        let latestLease = try #require(store.activeLease)

        registry.cancelTarget(using: staleLease)

        #expect(store.activeLease == latestLease)
        #expect(registry.session(for: latest.id) === latest)
        #expect(registry.canWrite(using: latestLease))
    }

    @Test("Target 하나를 취소해도 다른 Target과 Session은 유지한다")
    @MainActor
    func targetCancellationKeepsRemainingLease() throws {
        let first = TestPlaybackTargetStore(id: "first")
        let second = TestPlaybackTargetStore(id: "second")
        let plan = try makePlan(targetIDs: ["first", "second"])
        let bindings = try resolve(plan: plan, stores: [first, second])
        let registry = PlaybackSessionRegistry()
        let session = try registry.register(plan: plan, bindings: bindings)
        let firstLease = try #require(first.activeLease)
        let secondLease = try #require(second.activeLease)

        registry.cancelTarget(using: firstLease)

        #expect(first.activeLease == nil)
        #expect(second.activeLease == secondLease)
        #expect(session.activeTargetIDs == [second.id])
        #expect(session.state == .primingTargets)
        #expect(registry.canWrite(using: secondLease))
        #expect(registry.activeSessionCount == 1)
    }

    @Test("마지막 Target을 취소하면 Session을 한 번만 종료한다")
    @MainActor
    func lastTargetCancellationEndsSessionIdempotently() throws {
        let store = TestPlaybackTargetStore(id: "hero")
        let plan = try makePlan(targetIDs: ["hero"])
        let bindings = try resolve(plan: plan, stores: [store])
        let registry = PlaybackSessionRegistry()
        let session = try registry.register(plan: plan, bindings: bindings)
        let lease = try #require(store.activeLease)

        registry.cancelTarget(using: lease)
        registry.cancelTarget(using: lease)
        registry.cancel(sessionID: session.id)

        #expect(store.activeLease == nil)
        #expect(session.state == .cancelled)
        #expect(registry.activeSessionCount == 0)
    }

    @Test("Session 전체 Cancel은 자신의 Lease만 해제하고 Scheduler를 정리한다")
    @MainActor
    func sessionCancellationReleasesOwnershipAndScheduler() throws {
        let store = TestPlaybackTargetStore(id: "hero")
        let plan = try makePlan(targetIDs: ["hero"])
        let bindings = try resolve(plan: plan, stores: [store])
        let registry = PlaybackSessionRegistry()
        var session: PlaybackSession? = try registry.register(
            plan: plan,
            bindings: bindings
        )
        var scheduler: SchedulingHandleProbe? = SchedulingHandleProbe()
        session?.attachSchedulerHandle(scheduler!)
        weak let weakSession = session
        weak let weakScheduler = scheduler

        registry.cancel(sessionID: session!.id)

        #expect(store.activeLease == nil)
        #expect(scheduler?.cancelCount == 1)
        #expect(registry.activeSessionCount == 0)

        session = nil
        scheduler = nil
        #expect(weakSession == nil)
        #expect(weakScheduler == nil)
    }

    @Test("해제된 Target만 제거하고 마지막 Target 해제 시 Session을 종료한다")
    @MainActor
    func releasedTargetsArePrunedWithoutBeingRetained() throws {
        var first: TestPlaybackTargetStore? = TestPlaybackTargetStore(id: "first")
        var second: TestPlaybackTargetStore? = TestPlaybackTargetStore(id: "second")
        weak let weakFirst = first
        weak let weakSecond = second
        let plan = try makePlan(targetIDs: ["first", "second"])
        let bindings = try resolve(plan: plan, stores: [first!, second!])
        let registry = PlaybackSessionRegistry()
        let session = try registry.register(plan: plan, bindings: bindings)

        first = nil
        registry.removeReleasedTargets(sessionID: session.id)

        #expect(weakFirst == nil)
        #expect(session.activeTargetIDs == [TargetID("second")])
        #expect(registry.activeSessionCount == 1)

        second = nil
        registry.removeReleasedTargets(sessionID: session.id)

        #expect(weakSecond == nil)
        #expect(session.state == .cancelled)
        #expect(registry.activeSessionCount == 0)
    }

    @Test("정상 종료는 Lease와 Registry 항목을 제거한다")
    @MainActor
    func finishCleansSessionAndLease() throws {
        let store = TestPlaybackTargetStore(id: "hero")
        let plan = try makePlan(targetIDs: ["hero"])
        let bindings = try resolve(plan: plan, stores: [store])
        let registry = PlaybackSessionRegistry()
        let session = try registry.register(plan: plan, bindings: bindings)
        try session.transition(to: .scheduled)

        try registry.finish(sessionID: session.id)

        #expect(session.state == .finished)
        #expect(store.activeLease == nil)
        #expect(registry.activeSessionCount == 0)
    }

    @Test("Session 상태 모델은 허용된 방향으로만 전이한다")
    @MainActor
    func sessionStateRejectsInvalidTransition() throws {
        let store = TestPlaybackTargetStore(id: "hero")
        let plan = try makePlan(targetIDs: ["hero"])
        let bindings = try resolve(plan: plan, stores: [store])
        let session = PlaybackSession(
            id: PlaybackSessionID(),
            generation: 1,
            plan: plan,
            bindings: bindings
        )

        #expect(throws: PlaybackSessionTransitionError(
            from: .created,
            to: .running
        )) {
            try session.transition(to: .running)
        }

        try session.transition(to: .waitingForBindings)
        try session.transition(to: .primingTargets)
        try session.transition(to: .waitingForPresentation)
        try session.transition(to: .scheduled)
        try session.transition(to: .running)
        try session.finish()

        #expect(session.state == .finished)
        #expect(throws: PlaybackSessionTransitionError(
            from: .finished,
            to: .running
        )) {
            try session.transition(to: .running)
        }
    }

    @MainActor
    private func resolve(
        plan: CompiledPlaybackPlan,
        stores: [TestPlaybackTargetStore]
    ) throws -> ResolvedBindings {
        let snapshot = TargetBindingSnapshot(
            entries: stores.map {
                .init(targetID: $0.id, store: $0)
            }
        )

        return try TargetBindingResolver().resolve(
            plan: plan,
            snapshot: snapshot
        )
    }

    private func makePlan(targetIDs: [String]) throws -> CompiledPlaybackPlan {
        let nodes = targetIDs.map { targetID in
            TimelineNode.pulse(
                Pulse(target: TargetID(targetID)) {
                    Motion(
                        properties: [.opacity(from: 0, to: 1)],
                        easing: .bezier(.ease),
                        duration: 0.1
                    )
                }
            )
        }
        let timeline = Timeline {
            TimelineNode.parallel(nodes)
        }

        return try timeline.makeCompiledPlaybackPlan()
    }
}

@MainActor
private final class SchedulingHandleProbe: PlaybackSchedulingHandle {
    private(set) var cancelCount = 0

    var activeTaskCount: Int {
        cancelCount == 0 ? 1 : 0
    }

    func cancel() {
        cancelCount += 1
    }
}
