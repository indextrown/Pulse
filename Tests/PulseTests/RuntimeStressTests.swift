import Testing

@testable import Pulse

struct RuntimeStressTests {
    @Test("Replay 100회 뒤 최신 Session의 값과 소유권만 남는다")
    @MainActor
    func oneHundredReplaysKeepOnlyLatestSession() async throws {
        let clock = TestPlaybackClock()
        let observer = RendererWriteProbe()
        let runtime = makeRuntime(clock: clock, observer: observer)
        let store = SwiftUITargetStore(
            id: TargetID("replay-stress"),
            values: MotionValues()
        )

        for index in 1...100 {
            let pulse = Pulse(target: store.id) {
                Motion(
                    properties: [
                        .opacity(from: 0, to: Double(index) / 100),
                    ],
                    easing: .bezier(.out),
                    duration: 0.1,
                    delay: 1
                )
            }

            _ = try runtime.play(
                definition: PlaybackDefinitionSnapshot(pulse: pulse),
                bindings: bindingSnapshot(stores: [store])
            )
            await waitUntilRequestedDeadlineCount(index, clock: clock)

            #expect(runtime.activeSessionCount == 1)
            #expect(runtime.activeLeaseCount == 1)
            #expect(runtime.activeSchedulerTaskCount == 1)
        }

        await waitUntilPendingDeadlineCount(1, clock: clock)
        #expect(await clock.pendingDeadlinesSnapshot() == [.seconds(1)])
        #expect(observer.records.filter { $0.phase == .prime }.count == 100)
        #expect(observer.records.allSatisfy { $0.phase == .prime })

        await clock.advance(to: .seconds(1))
        await waitUntil {
            observer.records.contains { $0.phase == .end }
        }
        await waitUntilPendingDeadline(.seconds(1.1), clock: clock)
        await clock.advance(to: .seconds(1.1))
        await waitUntil { runtime.activeSessionCount == 0 }

        let endWrites = observer.records.filter { $0.phase == .end }
        #expect(endWrites.count == 1)
        #expect(store.values.opacity == 1)
        #expect(store.activeLease == nil)
        #expect(runtime.activeLeaseCount == 0)
        #expect(runtime.activeSchedulerTaskCount == 0)
        #expect(await clock.pendingDeadlinesSnapshot().isEmpty)
    }

    @Test("종료된 Session을 다시 Cancel해도 상태 쓰기와 정리가 반복되지 않는다")
    @MainActor
    func cancellationAfterFinishIsIdempotent() async throws {
        let clock = TestPlaybackClock()
        let observer = RendererWriteProbe()
        let runtime = makeRuntime(clock: clock, observer: observer)
        let store = SwiftUITargetStore(
            id: TargetID("finished-cancel"),
            values: MotionValues()
        )
        let pulse = Pulse(target: store.id) {
            Motion(
                properties: [.opacity(from: 0, to: 0.8)],
                easing: .bezier(.out),
                duration: 0.1
            )
        }

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: pulse),
            bindings: bindingSnapshot(stores: [store])
        )
        await clock.waitUntilSleeping(at: .seconds(0.1))
        await clock.advance(to: .seconds(0.1))
        await waitUntil { runtime.activeSessionCount == 0 }
        let writesAfterFinish = observer.records

        runtime.cancel(target: store)
        runtime.cancel(target: store)
        await clock.advance(to: .seconds(1))

        #expect(observer.records == writesAfterFinish)
        #expect(store.values.opacity == 0.8)
        #expect(runtime.activeSessionCount == 0)
        #expect(runtime.activeLeaseCount == 0)
        #expect(runtime.activeSchedulerTaskCount == 0)
    }

    @MainActor
    private func makeRuntime(
        clock: any PlaybackClock,
        observer: RendererWriteProbe
    ) -> PlaybackRuntime {
        PlaybackRuntime(
            presentationGate: SwiftUIPresentationGate(
                frameBoundaryProvider: TestFrameBoundaryProvider()
            ),
            scheduler: PlaybackScheduler(clock: clock),
            renderer: SwiftUIRenderer(observer: observer)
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
    private func waitUntil(
        _ condition: @escaping @MainActor () -> Bool
    ) async {
        for _ in 0..<1_000 where !condition() {
            await Task.yield()
        }
    }

    private func waitUntilRequestedDeadlineCount(
        _ expectedCount: Int,
        clock: TestPlaybackClock
    ) async {
        for _ in 0..<1_000 {
            if await clock.requestedDeadlinesSnapshot().count >= expectedCount {
                return
            }

            await Task.yield()
        }
    }

    private func waitUntilPendingDeadlineCount(
        _ expectedCount: Int,
        clock: TestPlaybackClock
    ) async {
        for _ in 0..<2_000 {
            if await clock.pendingDeadlinesSnapshot().count == expectedCount {
                return
            }

            await Task.yield()
        }
    }

    private func waitUntilPendingDeadline(
        _ deadline: Duration,
        clock: TestPlaybackClock
    ) async {
        for _ in 0..<2_000 {
            if await clock.pendingDeadlinesSnapshot().contains(deadline) {
                return
            }

            await Task.yield()
        }
    }
}
