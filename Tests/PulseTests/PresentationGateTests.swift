import Testing

@testable import Pulse

struct PresentationGateTests {
    @Test("Readiness는 중복 신호를 제외하고 Target 수만큼만 처리한다")
    func readinessCountsEachTargetOnce() {
        var readiness = PlaybackReadiness(targets: Set(0..<10_000))

        for target in 0..<10_000 {
            readiness.markReady(target)
            readiness.markReady(target)
        }

        #expect(readiness.remainingTargetCount == 0)
        #expect(readiness.isReady)
    }

    @Test("visible Target은 Mount 즉시 Ready가 된다")
    @MainActor
    func visibleTargetIsReadyOnMount() async throws {
        let provider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: provider)
        let store = makeStore(id: "visible")
        let token = TargetMountToken()

        gate.mount(
            store: store,
            token: token,
            requiresFrameBoundary: false
        )
        try await awaitReady(gate: gate, stores: [store])

        #expect(store.presentationState == .ready)
        #expect(gate.readyTargetCount == 1)
        #expect(provider.requestCount == 0)
    }

    @Test("hidden Target은 공유 Frame 뒤 Ready가 된다")
    @MainActor
    func hiddenTargetWaitsForFrame() async throws {
        let provider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: provider)
        let store = makeStore(id: "hidden", hidden: true)
        let token = TargetMountToken()

        gate.mount(
            store: store,
            token: token,
            requiresFrameBoundary: true
        )
        let readinessTask = makeReadinessTask(gate: gate, stores: [store])

        await provider.waitUntilRequestCount(1)
        #expect(store.presentationState == .mountedWaitingForPresentation)
        #expect(store.values.opacity == 0)
        #expect(gate.readyTargetCount == 0)

        provider.advanceFrame()
        try await readinessTask.value

        #expect(store.presentationState == .ready)
        #expect(gate.readyTargetCount == 1)
        #expect(gate.readinessWaiterCount == 0)
    }

    @Test("활성 Container Transition은 Frame을 기다리지 않고 Target을 준비한다")
    @MainActor
    func activeContainerTransitionStartsWithoutFrame() async throws {
        let frameProvider = TestFrameBoundaryProvider()
        let transitionProvider = TestContainerTransitionProvider(
            result: .started
        )
        let gate = SwiftUIPresentationGate(
            frameBoundaryProvider: frameProvider,
            containerTransitionProvider: transitionProvider
        )
        let store = makeStore(id: "transition", hidden: true)

        gate.mount(
            store: store,
            token: TargetMountToken(),
            requiresFrameBoundary: true
        )
        try await awaitReady(gate: gate, stores: [store])

        #expect(store.presentationState == .ready)
        #expect(transitionProvider.requestCount == 1)
        #expect(frameProvider.requestCount == 0)
    }

    @Test("전환 시작 등록이 거절되면 추가 Frame 없이 즉시 준비한다")
    @MainActor
    func rejectedContainerTransitionStartsWithoutFrame() async throws {
        let frameProvider = TestFrameBoundaryProvider()
        let transitionProvider = TestContainerTransitionProvider(
            result: .rejected
        )
        let gate = SwiftUIPresentationGate(
            frameBoundaryProvider: frameProvider,
            containerTransitionProvider: transitionProvider
        )
        let store = makeStore(id: "rejected", hidden: true)

        gate.mount(
            store: store,
            token: TargetMountToken(),
            requiresFrameBoundary: true
        )
        try await awaitReady(gate: gate, stores: [store])

        #expect(store.presentationState == .ready)
        #expect(transitionProvider.requestCount == 1)
        #expect(frameProvider.requestCount == 0)
    }

    @Test("같은 표시 주기의 여러 Target은 Frame 요청 하나를 공유한다")
    @MainActor
    func targetsInSameBatchShareFrameRequest() async throws {
        let provider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: provider)
        let first = makeStore(id: "first", hidden: true)
        let second = makeStore(id: "second", hidden: true)

        gate.mount(
            store: first,
            token: TargetMountToken(),
            requiresFrameBoundary: true
        )
        gate.mount(
            store: second,
            token: TargetMountToken(),
            requiresFrameBoundary: true
        )
        let readinessTask = makeReadinessTask(
            gate: gate,
            stores: [first, second]
        )

        await provider.waitUntilRequestCount(1)
        #expect(gate.pendingTargetCount == 0)

        provider.advanceFrame()
        try await readinessTask.value

        #expect(first.presentationState == .ready)
        #expect(second.presentationState == .ready)
        #expect(provider.requestCount == 1)
    }

    @Test("Frame 대기 중 Mount된 Target은 다음 Batch에서 준비된다")
    @MainActor
    func mountDuringFrameWaitUsesNextBatch() async throws {
        let provider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: provider)
        let first = makeStore(id: "first", hidden: true)
        let second = makeStore(id: "second", hidden: true)

        gate.mount(
            store: first,
            token: TargetMountToken(),
            requiresFrameBoundary: true
        )
        await provider.waitUntilRequestCount(1)

        gate.mount(
            store: second,
            token: TargetMountToken(),
            requiresFrameBoundary: true
        )
        provider.advanceFrame()
        await provider.waitUntilRequestCount(2)

        #expect(first.presentationState == .ready)
        #expect(second.presentationState == .mountedWaitingForPresentation)

        provider.advanceFrame()
        try await awaitReady(gate: gate, stores: [first, second])

        #expect(second.presentationState == .ready)
        #expect(provider.requestCount == 2)
    }

    @Test("Frame 전 Unmount와 재진입은 오래된 Batch를 무효화한다")
    @MainActor
    func remountInvalidatesStaleFrameBatch() async throws {
        let provider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: provider)
        let store = makeStore(id: "hero", hidden: true)
        let firstToken = TargetMountToken()
        let secondToken = TargetMountToken()

        gate.mount(
            store: store,
            token: firstToken,
            requiresFrameBoundary: true
        )
        await provider.waitUntilRequestCount(1)

        gate.unmount(store: store, token: firstToken)
        gate.mount(
            store: store,
            token: secondToken,
            requiresFrameBoundary: true
        )
        provider.advanceFrame()
        await provider.waitUntilRequestCount(2)

        #expect(store.presentationState == .mountedWaitingForPresentation)
        #expect(gate.readyTargetCount == 0)

        provider.advanceFrame()
        try await awaitReady(gate: gate, stores: [store])

        #expect(store.presentationState == .ready)
        #expect(provider.requestCount == 2)
    }

    @Test("같은 Store의 Mount 하나가 남아 있으면 Target은 Ready가 된다")
    @MainActor
    func remainingMountKeepsTargetPresented() async throws {
        let provider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: provider)
        let store = makeStore(id: "shared", hidden: true)
        let firstToken = TargetMountToken()
        let secondToken = TargetMountToken()

        gate.mount(
            store: store,
            token: firstToken,
            requiresFrameBoundary: true
        )
        gate.mount(
            store: store,
            token: secondToken,
            requiresFrameBoundary: true
        )
        gate.unmount(store: store, token: firstToken)

        await provider.waitUntilRequestCount(1)
        provider.advanceFrame()
        try await awaitReady(gate: gate, stores: [store])

        #expect(store.presentationState == .ready)
        #expect(gate.readyTargetCount == 1)

        gate.unmount(store: store, token: secondToken)
        #expect(store.presentationState == .unmounted)
        #expect(gate.readyTargetCount == 0)
    }

    @Test("취소된 준비 대기는 Gate에서 제거된다")
    @MainActor
    func cancellationRemovesReadinessWaiter() async {
        let provider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: provider)
        let store = makeStore(id: "not-mounted", hidden: true)
        let readinessTask = makeReadinessTask(gate: gate, stores: [store])

        await waitUntil { gate.readinessWaiterCount == 1 }
        readinessTask.cancel()

        do {
            try await readinessTask.value
            Issue.record("Cancelled readiness unexpectedly completed.")
        } catch is CancellationError {
            // Expected cancellation path.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        #expect(gate.readinessWaiterCount == 0)
    }

    @Test("Frame 대기 중 해제된 Store는 보관하지 않고 Waiter를 실패시킨다")
    @MainActor
    func releasedStoreFailsReadinessWithoutRetention() async {
        let provider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: provider)
        var store: SwiftUITargetStore? = makeStore(id: "released", hidden: true)
        weak let weakStore = store
        let key = gate.presentationKey(for: store!)

        gate.mount(
            store: store!,
            token: TargetMountToken(),
            requiresFrameBoundary: true
        )
        let readinessTask = Task { @MainActor in
            try await gate.awaitReady(for: [key])
        }

        await provider.waitUntilRequestCount(1)
        store = nil
        #expect(weakStore == nil)

        provider.advanceFrame()

        do {
            try await readinessTask.value
            Issue.record("Released Target readiness unexpectedly completed.")
        } catch let error as SwiftUIPresentationGateError {
            #expect(error == .releasedTarget(TargetID("released")))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        #expect(gate.readinessWaiterCount == 0)
        #expect(gate.readyTargetCount == 0)
    }

    @Test("Ready Target의 Replay는 새 Frame을 기다리지 않는다")
    @MainActor
    func readyTargetDoesNotWaitAgain() async throws {
        let provider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: provider)
        let store = makeStore(id: "replay", hidden: true)

        gate.mount(
            store: store,
            token: TargetMountToken(),
            requiresFrameBoundary: true
        )
        await provider.waitUntilRequestCount(1)
        provider.advanceFrame()
        try await awaitReady(gate: gate, stores: [store])
        try await awaitReady(gate: gate, stores: [store])

        #expect(provider.requestCount == 1)
        #expect(gate.readinessWaiterCount == 0)
    }

    @MainActor
    private func makeStore(
        id: String,
        hidden: Bool = false
    ) -> SwiftUITargetStore {
        SwiftUITargetStore(
            id: TargetID(id),
            values: hidden ? MotionValues(opacity: 0) : MotionValues(),
            waitsForInitialPresentation: hidden
        )
    }

    @MainActor
    private func makeReadinessTask(
        gate: SwiftUIPresentationGate,
        stores: [SwiftUITargetStore]
    ) -> Task<Void, any Error> {
        let keys = Set(stores.map(gate.presentationKey(for:)))

        return Task { @MainActor in
            try await gate.awaitReady(for: keys)
        }
    }

    @MainActor
    private func awaitReady(
        gate: SwiftUIPresentationGate,
        stores: [SwiftUITargetStore]
    ) async throws {
        let keys = Set(stores.map(gate.presentationKey(for:)))
        try await gate.awaitReady(for: keys)
    }

    @MainActor
    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
        for _ in 0..<100 where !condition() {
            await Task.yield()
        }
    }
}
