import Testing

@testable import Pulse

struct RuntimeMemoryTests {
    @Test("정상 종료 뒤 Playback Session과 Lease가 해제된다")
    @MainActor
    func finishedPlaybackReleasesSessionAndLease() async throws {
        let clock = TestPlaybackClock()
        let runtime = makeRuntime(clock: clock)
        let store = makeStore(id: "finished-release")
        let pulse = Pulse(target: store.id) {
            opacityMotion(duration: 0.1)
        }
        let optionalSessionID = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: pulse),
            bindings: bindingSnapshot(stores: [store])
        )
        let sessionID = try #require(optionalSessionID)
        weak let weakSession = runtime.session(for: sessionID)

        #expect(weakSession != nil)
        await clock.waitUntilSleeping(at: .seconds(0.1))
        await clock.advance(to: .seconds(0.1))
        await waitUntil { runtime.activeSessionCount == 0 }

        #expect(weakSession == nil)
        #expect(store.activeLease == nil)
        #expect(runtime.activeLeaseCount == 0)
        #expect(runtime.activeSchedulerTaskCount == 0)
    }

    @Test("Presentation 대기 취소 뒤 Session과 Gate Waiter가 해제된다")
    @MainActor
    func presentationCancellationReleasesSessionAndWaiter() async throws {
        let clock = TestPlaybackClock()
        let frameProvider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: frameProvider)
        let runtime = PlaybackRuntime(
            presentationGate: gate,
            scheduler: PlaybackScheduler(clock: clock)
        )
        let store = SwiftUITargetStore(
            id: TargetID("presentation-release"),
            values: MotionValues(opacity: 0),
            waitsForInitialPresentation: true
        )
        let pulse = Pulse(target: store.id) {
            opacityMotion(duration: 0.1)
        }
        let optionalSessionID = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: pulse),
            bindings: bindingSnapshot(stores: [store])
        )
        let sessionID = try #require(optionalSessionID)
        weak let weakSession = runtime.session(for: sessionID)

        await waitUntil { gate.readinessWaiterCount == 1 }
        runtime.cancel(target: store)
        await waitUntil {
            gate.readinessWaiterCount == 0
                && runtime.activeSessionCount == 0
        }

        #expect(weakSession == nil)
        #expect(store.activeLease == nil)
        #expect(runtime.activeStartupTaskCount == 0)
        #expect(runtime.activeSchedulerTaskCount == 0)
        #expect(!gate.hasInFlightPresentationBatch)
    }

    @MainActor
    private func makeRuntime(clock: any PlaybackClock) -> PlaybackRuntime {
        PlaybackRuntime(
            presentationGate: SwiftUIPresentationGate(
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
    private func makeStore(id: String) -> SwiftUITargetStore {
        SwiftUITargetStore(
            id: TargetID(id),
            values: MotionValues()
        )
    }

    private func opacityMotion(duration: Double) -> Motion {
        Motion(
            properties: [.opacity(from: 0, to: 1)],
            easing: .bezier(.out),
            duration: duration
        )
    }

    @MainActor
    private func waitUntil(
        _ condition: @escaping @MainActor () -> Bool
    ) async {
        for _ in 0..<1_000 where !condition() {
            await Task.yield()
        }
    }
}
