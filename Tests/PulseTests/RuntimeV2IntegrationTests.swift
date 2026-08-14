import Testing

@testable import Pulse

struct RuntimeV2IntegrationTests {
    @Test("Runtime V2는 Prime 뒤 절대 Deadline Scheduler로 재생을 완료한다")
    @MainActor
    func runtimePrimesSchedulesAndFinishes() async throws {
        let clock = TestPlaybackClock()
        let runtime = makeRuntime(clock: clock)
        let store = makeStore(id: "hero", opacity: 0.5)
        let pulse = Pulse(target: store.id) {
            opacityMotion(from: 0.1, to: 0.9, duration: 0.2)
        }

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: pulse),
            bindings: bindingSnapshot(stores: [store])
        )

        #expect(store.values.opacity == 0.1)
        #expect(runtime.isPlaying(target: store))

        await waitUntil { store.values.opacity == 0.9 }
        await clock.waitUntilSleeping(at: .seconds(0.2))
        await clock.advance(to: .seconds(0.2))
        await waitUntil { runtime.activeSessionCount == 0 }

        #expect(store.values.opacity == 0.9)
        #expect(!runtime.isPlaying(target: store))
    }

    @Test("숨겨진 Target은 공유 Presentation Frame 전 Scheduler를 시작하지 않는다")
    @MainActor
    func hiddenTargetWaitsForPresentationGate() async throws {
        let clock = TestPlaybackClock()
        let frameProvider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: frameProvider)
        let runtime = makeRuntime(
            clock: clock,
            presentationGate: gate
        )
        let store = makeStore(id: "hidden", opacity: 0, hidden: true)
        let pulse = Pulse(target: store.id) {
            opacityMotion(from: 0, to: 1, duration: 0.2)
        }

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: pulse),
            bindings: bindingSnapshot(stores: [store])
        )
        gate.mount(
            store: store,
            token: TargetMountToken(),
            requiresFrameBoundary: true
        )

        await frameProvider.waitUntilRequestCount(1)
        #expect(await clock.requestedDeadlinesSnapshot().isEmpty)
        #expect(store.values.opacity == 0)

        frameProvider.advanceFrame()
        await waitUntil { store.values.opacity == 1 }
        await clock.waitUntilSleeping(at: .seconds(0.2))
        await clock.advance(to: .seconds(0.2))
        await waitUntil { runtime.activeSessionCount == 0 }

        #expect(store.values.opacity == 1)
    }

    @Test("활성 Container Transition에서는 Frame 없이 Scheduler를 시작한다")
    @MainActor
    func activeContainerTransitionStartsSchedulerWithoutFrame() async throws {
        let clock = TestPlaybackClock()
        let frameProvider = TestFrameBoundaryProvider()
        let transitionProvider = TestContainerTransitionProvider(
            result: .started
        )
        let gate = SwiftUIPresentationGate(
            frameBoundaryProvider: frameProvider,
            containerTransitionProvider: transitionProvider
        )
        let runtime = makeRuntime(clock: clock, presentationGate: gate)
        let store = makeStore(id: "transition", opacity: 0, hidden: true)
        let pulse = Pulse(target: store.id) {
            opacityMotion(from: 0, to: 1, duration: 0.2)
        }

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: pulse),
            bindings: bindingSnapshot(stores: [store])
        )
        gate.mount(
            store: store,
            token: TargetMountToken(),
            requiresFrameBoundary: true
        )

        await waitUntil { store.values.opacity == 1 }
        await clock.waitUntilSleeping(at: .seconds(0.2))

        #expect(transitionProvider.requestCount == 1)
        #expect(frameProvider.requestCount == 0)

        await clock.advance(to: .seconds(0.2))
        await waitUntil { runtime.activeSessionCount == 0 }
    }

    @Test("Presentation 대기 중 Cancel은 Waiter와 Session을 함께 제거한다")
    @MainActor
    func cancellationWhileWaitingRemovesStartupWork() async throws {
        let clock = TestPlaybackClock()
        let frameProvider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: frameProvider)
        let runtime = makeRuntime(
            clock: clock,
            presentationGate: gate
        )
        let store = makeStore(id: "waiting", opacity: 0, hidden: true)
        let pulse = Pulse(target: store.id) {
            opacityMotion(from: 0, to: 1, duration: 0.2)
        }

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: pulse),
            bindings: bindingSnapshot(stores: [store])
        )
        await waitUntil { gate.readinessWaiterCount == 1 }

        runtime.cancel(target: store)
        await waitUntil { gate.readinessWaiterCount == 0 }

        #expect(runtime.activeSessionCount == 0)
        #expect(store.activeLease == nil)
        #expect(store.values.opacity == 0)
        #expect(await clock.requestedDeadlinesSnapshot().isEmpty)
    }

    @Test("Replay는 이전 Scheduler를 취소하고 최신 Lease의 값만 남긴다")
    @MainActor
    func replayKeepsOnlyLatestSessionWrites() async throws {
        let clock = TestPlaybackClock()
        let runtime = makeRuntime(clock: clock)
        let store = makeStore(id: "replay")
        let previous = Pulse(target: store.id) {
            opacityMotion(from: 0.1, to: 0.9, duration: 0.1, delay: 1)
        }
        let latest = Pulse(target: store.id) {
            opacityMotion(from: 0.2, to: 0.6, duration: 0.2)
        }

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: previous),
            bindings: bindingSnapshot(stores: [store])
        )
        await clock.waitUntilSleeping(at: .seconds(1))

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: latest),
            bindings: bindingSnapshot(stores: [store])
        )
        await waitUntil { store.values.opacity == 0.6 }
        await clock.waitUntilSleeping(at: .seconds(0.2))
        await clock.advance(to: .seconds(0.2))
        await waitUntil { runtime.activeSessionCount == 0 }
        await clock.advance(to: .seconds(2))

        #expect(store.values.opacity == 0.6)
        #expect(store.activeLease == nil)
        #expect(await clock.pendingDeadlinesSnapshot().isEmpty)
    }

    @Test("Target Cancel은 현재 값을 유지하고 이후 Motion만 중단한다")
    @MainActor
    func targetCancellationKeepsCurrentValues() async throws {
        let clock = TestPlaybackClock()
        let runtime = makeRuntime(clock: clock)
        let store = makeStore(id: "cancel-current")
        let pulse = Pulse(target: store.id) {
            opacityMotion(from: 0.1, to: 0.4, duration: 0.1)
            opacityMotion(from: 0.4, to: 0.9, duration: 0.1, delay: 0.2)
        }

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: pulse),
            bindings: bindingSnapshot(stores: [store])
        )
        await waitUntil { store.values.opacity == 0.4 }
        await clock.waitUntilSleeping(at: .seconds(0.3))

        runtime.cancel(target: store)
        await clock.advance(to: .seconds(1))

        #expect(store.values.opacity == 0.4)
        #expect(store.activeLease == nil)
        #expect(runtime.activeSessionCount == 0)
    }

    @Test("실행 중 해제된 Target은 건너뛰고 남은 Target은 완료한다")
    @MainActor
    func releasedTargetDoesNotStopRemainingTarget() async throws {
        let clock = TestPlaybackClock()
        let runtime = makeRuntime(clock: clock)
        var releasedStore: SwiftUITargetStore? = makeStore(id: "released")
        weak let weakReleasedStore = releasedStore
        let survivingStore = makeStore(id: "surviving")
        let timeline = Timeline {
            parallel {
                Pulse(target: TargetID("released")) {
                    opacityMotion(from: 0, to: 0.5, duration: 0.1, delay: 0.2)
                }
                Pulse(target: survivingStore.id) {
                    opacityMotion(from: 0, to: 0.8, duration: 0.1, delay: 0.2)
                }
            }
        }

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(timeline: timeline),
            bindings: bindingSnapshot(stores: [releasedStore!, survivingStore])
        )
        releasedStore = nil
        #expect(weakReleasedStore == nil)

        await clock.waitUntilSleeping(at: .seconds(0.2))
        await clock.advance(to: .seconds(0.2))
        await waitUntil { survivingStore.values.opacity == 0.8 }
        await clock.waitUntilSleeping(at: .seconds(0.3))
        await clock.advance(to: .seconds(0.3))
        await waitUntil { runtime.activeSessionCount == 0 }

        #expect(survivingStore.values.opacity == 0.8)
        #expect(survivingStore.activeLease == nil)
    }

    @Test("Binding 실패는 연결된 다른 Target도 부분 Prime하지 않는다")
    @MainActor
    func bindingFailureDoesNotPartiallyPrimeTargets() throws {
        let runtime = makeRuntime(clock: TestPlaybackClock())
        let boundStore = makeStore(id: "bound", opacity: 0.4)
        let timeline = Timeline {
            parallel {
                Pulse(target: boundStore.id) {
                    opacityMotion(from: 0, to: 1, duration: 0.2)
                }
                Pulse(target: TargetID("missing")) {
                    opacityMotion(from: 0, to: 1, duration: 0.2)
                }
            }
        }

        #expect(throws: PlaybackRuntimeError.binding(
            .missingBinding(TargetID("missing"))
        )) {
            try runtime.play(
                definition: PlaybackDefinitionSnapshot(timeline: timeline),
                bindings: bindingSnapshot(stores: [boundStore])
            )
        }

        #expect(boundStore.values.opacity == 0.4)
        #expect(boundStore.activeLease == nil)
        #expect(runtime.activeSessionCount == 0)
    }

    @Test("공개 Pulse와 Timeline API는 Runtime V2에서도 같은 DSL로 재생한다")
    @MainActor
    func publicPlaybackAPIsDelegateToRuntimeV2() async throws {
        let pulseTarget = PulseTarget(id: "public-pulse")
        let pulse = Pulse(target: pulseTarget) {
            opacityMotion(from: 0.2, to: 0.7, duration: 0.01)
        }

        PlaybackRuntimeSelector.withMode(.runtimeV2) {
            pulse.play()
        }
        try await waitUntilPlaybackFinishes([pulseTarget])
        #expect(pulseTarget.values.opacity == 0.7)

        let first = PulseTarget(id: "public-timeline-first")
        let second = PulseTarget(id: "public-timeline-second")
        let timeline = Timeline {
            parallel {
                Pulse(target: first) {
                    opacityMotion(from: 0.1, to: 0.8, duration: 0.01)
                }
                Pulse(target: second) {
                    opacityMotion(from: 0.2, to: 0.9, duration: 0.01)
                }
            }
        }

        PlaybackRuntimeSelector.withMode(.runtimeV2) {
            timeline.play()
        }
        try await waitUntilPlaybackFinishes([first, second])

        #expect(first.values.opacity == 0.8)
        #expect(second.values.opacity == 0.9)
    }

    @Test("PulsePlayer는 Runtime V2에서도 오류와 Target 제어 계약을 유지한다")
    @MainActor
    func pulsePlayerPreservesRuntimeV2Contract() async throws {
        let player = PulsePlayer()
        let target = PulseTarget(id: "v2-player")
        let validPulse = Pulse(target: target.id) {
            opacityMotion(from: 0.2, to: 0.8, duration: 0.05, delay: 0.1)
        }

        try PlaybackRuntimeSelector.withMode(.runtimeV2) {
            try player.play(validPulse, on: target)
        }
        #expect(player.isPlaying(target: target.id))
        #expect(target.values.opacity == 0.2)

        player.cancel(target: target.id)
        try await Task.sleep(for: .milliseconds(170))

        #expect(target.values.opacity == 0.2)
        #expect(!player.isPlaying(target: target.id))

        let invalidPulse = Pulse(
            target: target.id,
            motions: [Motion(properties: [], easing: .spring(.basic))]
        )

        #expect(throws: PulseScheduleError.emptyProperties(motionIndex: 0)) {
            try PlaybackRuntimeSelector.withMode(.runtimeV2) {
                try player.play(invalidPulse, on: target)
            }
        }
    }

    @MainActor
    private func makeRuntime(
        clock: any PlaybackClock,
        presentationGate: SwiftUIPresentationGate? = nil
    ) -> PlaybackRuntime {
        PlaybackRuntime(
            presentationGate: presentationGate
                ?? SwiftUIPresentationGate(
                    frameBoundaryProvider: TestFrameBoundaryProvider()
                ),
            scheduler: PlaybackScheduler(clock: clock)
        )
    }

    @MainActor
    private func bindingSnapshot(
        stores: [SwiftUITargetStore]
    ) -> TargetBindingSnapshot {
        TargetBindingSnapshot(
            entries: stores.map {
                .init(targetID: $0.id, store: $0)
            }
        )
    }

    @MainActor
    private func makeStore(
        id: String,
        opacity: Double = 1,
        hidden: Bool = false
    ) -> SwiftUITargetStore {
        SwiftUITargetStore(
            id: TargetID(id),
            values: MotionValues(opacity: opacity),
            waitsForInitialPresentation: hidden
        )
    }

    private func opacityMotion(
        from: Double,
        to: Double,
        duration: Double,
        delay: Double = 0
    ) -> Motion {
        Motion(
            properties: [.opacity(from: from, to: to)],
            easing: .bezier(.out),
            duration: duration,
            delay: delay
        )
    }

    @MainActor
    private func waitUntil(
        _ condition: @escaping @MainActor () -> Bool
    ) async {
        for _ in 0..<200 where !condition() {
            await Task.yield()
        }
    }

    @MainActor
    private func waitUntilPlaybackFinishes(
        _ targets: [PulseTarget]
    ) async throws {
        for _ in 0..<100 {
            guard targets.contains(where: \.isPlaying) else {
                return
            }

            try await Task.sleep(for: .milliseconds(5))
        }
    }
}
