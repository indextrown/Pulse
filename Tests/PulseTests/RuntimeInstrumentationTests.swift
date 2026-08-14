import Testing

@testable import Pulse

struct RuntimeInstrumentationTests {
    @Test("Benchmark 입력 생성기는 충돌 여부와 Motion 수를 보존한다")
    func benchmarkFixturesPreserveScenarioContracts() throws {
        for scenario in RuntimeBenchmarkScenario.allCases {
            let workload = RuntimeBenchmarkFixture.make(
                motionCount: 100,
                targetCount: 20,
                scenario: scenario
            )

            if workload.expectsConflict {
                #expect(throws: PlaybackPlanCompilerError.self) {
                    try PlaybackPlanCompiler.compile(workload.definition)
                }
            } else {
                let plan = try PlaybackPlanCompiler.compile(workload.definition)
                #expect(plan.startBatches.flatMap(\.motions).count == 100)
                #expect(plan.targetIDs.count == 20)
            }
        }
    }

    @Test("Compiler의 정렬 외 단계는 Motion 수에 선형으로 증가한다")
    func compilerStagesGrowLinearlyWithMotionCount() throws {
        for size in RuntimeBenchmarkFixture.sizes {
            let workload = RuntimeBenchmarkFixture.make(
                motionCount: size.motions,
                targetCount: size.targets,
                scenario: .wideParallel
            )
            let result = try PlaybackPlanCompiler.compileWithMetrics(
                workload.definition
            )
            let metrics = result.metrics

            #expect(metrics.nodeVisitCount == size.targets + 2)
            #expect(metrics.motionValidationCount == size.motions)
            #expect(metrics.sortInputCount == size.motions)
            #expect(metrics.conflictInspectionCount == size.motions)
            #expect(metrics.conflictComparisonCount == size.motions - size.targets)
            #expect(metrics.trackMotionInsertionCount == size.motions)
            #expect(metrics.batchMotionInsertionCount == size.motions)
            #expect(metrics.trackCount == size.targets)
            #expect(metrics.batchCount == result.plan.startBatches.count)
            #expect(result.plan.tracks.values.flatMap(\.motions).count == size.motions)
            #expect(result.plan.startBatches.flatMap(\.motions).count == size.motions)
        }
    }

    @Test("표시 Batch는 Frame 하나를 공유하고 Session은 Scheduler Task 하나만 사용한다")
    @MainActor
    func presentationBatchSharesOneFrameAndSchedulerTask() async throws {
        let clock = TestPlaybackClock()
        let frameProvider = TestFrameBoundaryProvider()
        let gate = SwiftUIPresentationGate(frameBoundaryProvider: frameProvider)
        let runtime = PlaybackRuntime(
            presentationGate: gate,
            scheduler: PlaybackScheduler(clock: clock)
        )
        let stores = (0..<4).map { index in
            SwiftUITargetStore(
                id: TargetID("hidden-\(index)"),
                values: MotionValues(opacity: 0),
                waitsForInitialPresentation: true
            )
        }
        let timeline = Timeline {
            TimelineNode.parallel(stores.map { store in
                .pulse(Pulse(target: store.id) {
                    opacityMotion(from: 0, to: 1, duration: 0.1)
                })
            })
        }

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(timeline: timeline),
            bindings: bindingSnapshot(stores: stores)
        )

        #expect(runtime.activeSessionCount == 1)
        #expect(runtime.activeLeaseCount == 4)
        #expect(runtime.activeStartupTaskCount == 1)
        #expect(runtime.activeSchedulerTaskCount == 0)

        for store in stores {
            gate.mount(
                store: store,
                token: TargetMountToken(),
                requiresFrameBoundary: true
            )
        }

        await frameProvider.waitUntilRequestCount(1)
        #expect(frameProvider.requestCount == 1)
        #expect(gate.readinessWaiterCount == 1)

        frameProvider.advanceFrame()
        await waitUntil {
            runtime.activeStartupTaskCount == 0
                && runtime.activeSchedulerTaskCount == 1
        }
        #expect(frameProvider.requestCount == 1)

        await clock.waitUntilSleeping(at: .seconds(0.1))
        await clock.advance(to: .seconds(0.1))
        await waitUntil { runtime.activeSessionCount == 0 }

        #expect(runtime.activeLeaseCount == 0)
        #expect(runtime.activeStartupTaskCount == 0)
        #expect(runtime.activeSchedulerTaskCount == 0)
        #expect(gate.readinessWaiterCount == 0)
    }

    @Test("Cancel 뒤 Renderer 상태 쓰기는 증가하지 않는다")
    @MainActor
    func cancellationStopsRendererWrites() async throws {
        let clock = TestPlaybackClock()
        let observer = RendererWriteProbe()
        let runtime = PlaybackRuntime(
            presentationGate: SwiftUIPresentationGate(
                frameBoundaryProvider: TestFrameBoundaryProvider()
            ),
            scheduler: PlaybackScheduler(clock: clock),
            renderer: SwiftUIRenderer(observer: observer)
        )
        let store = SwiftUITargetStore(
            id: TargetID("cancelled"),
            values: MotionValues()
        )
        let pulse = Pulse(target: store.id) {
            Motion(
                properties: [.opacity(from: 0, to: 1)],
                easing: .bezier(.out),
                duration: 0.1,
                delay: 1
            )
        }

        _ = try runtime.play(
            definition: PlaybackDefinitionSnapshot(pulse: pulse),
            bindings: bindingSnapshot(stores: [store])
        )
        await clock.waitUntilSleeping(at: .seconds(1))
        #expect(observer.records.map(\.phase) == [.prime])

        runtime.cancel(target: store)
        let writeCountAfterCancel = observer.records.count
        await clock.advance(to: .seconds(2))

        #expect(observer.records.count == writeCountAfterCancel)
        #expect(runtime.activeSessionCount == 0)
        #expect(runtime.activeLeaseCount == 0)
        #expect(runtime.activeSchedulerTaskCount == 0)
    }

    @Test("같은 Batch의 Target 쓰기는 한 Frame 안에서 선언 순서대로 끝난다")
    @MainActor
    func sameBatchWritesStayWithinOneFrame() throws {
        let stores = (0..<20).map { index in
            SwiftUITargetStore(
                id: TargetID("batch-\(index)"),
                values: MotionValues()
            )
        }
        let timeline = Timeline {
            TimelineNode.parallel(stores.map { store in
                .pulse(Pulse(target: store.id) {
                    opacityMotion(from: 0, to: 1, duration: 0.1)
                })
            })
        }
        let plan = try PlaybackPlanCompiler.compile(
            PlaybackDefinitionSnapshot(timeline: timeline)
        )
        let bindings = try TargetBindingResolver().resolve(
            plan: plan,
            snapshot: bindingSnapshot(stores: stores)
        )
        let registry = PlaybackSessionRegistry()
        let session = try registry.register(plan: plan, bindings: bindings)
        let observer = RendererWriteProbe()
        let renderer = SwiftUIRenderer(observer: observer)

        try renderer.prime(
            plan: plan,
            session: session,
            registry: registry
        )
        renderer.render(
            try #require(plan.startBatches.first),
            session: session,
            registry: registry
        )

        let endWrites = observer.records.filter { $0.phase == .end }
        let firstWrite = try #require(endWrites.first)
        let lastWrite = try #require(endWrites.last)
        let spread = firstWrite.timestamp.duration(to: lastWrite.timestamp)

        #expect(endWrites.count == stores.count)
        #expect(endWrites.map(\.declarationIndex) == Array(0..<stores.count))
        #expect(endWrites.allSatisfy { $0.batchOffset == .zero })
        #expect(spread < .milliseconds(16))
    }

    @Test("Renderer는 Motion 경계당 필요한 상태만 기록한다")
    @MainActor
    func rendererWritesOnlyRequiredMotionBoundaries() throws {
        let store = SwiftUITargetStore(
            id: TargetID("write-count"),
            values: MotionValues()
        )
        let pulse = Pulse(target: store.id) {
            opacityMotion(from: 0, to: 0.5, duration: 0.1)
            Motion(
                properties: [.scale(from: 0.9, to: 1)],
                easing: .bezier(.out),
                duration: 0.1
            )
        }
        let plan = try PlaybackPlanCompiler.compile(
            PlaybackDefinitionSnapshot(pulse: pulse)
        )
        let bindings = try TargetBindingResolver().resolve(
            plan: plan,
            snapshot: bindingSnapshot(stores: [store])
        )
        let registry = PlaybackSessionRegistry()
        let session = try registry.register(plan: plan, bindings: bindings)
        let observer = RendererWriteProbe()
        let renderer = SwiftUIRenderer(observer: observer)

        try renderer.prime(
            plan: plan,
            session: session,
            registry: registry
        )
        for batch in plan.startBatches {
            renderer.render(batch, session: session, registry: registry)
        }

        #expect(observer.records.map(\.phase) == [
            .prime,
            .end,
            .start,
            .end,
        ])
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

    private func opacityMotion(
        from: Double,
        to: Double,
        duration: Double
    ) -> Motion {
        Motion(
            properties: [.opacity(from: from, to: to)],
            easing: .bezier(.out),
            duration: duration
        )
    }

    @MainActor
    private func waitUntil(
        _ condition: @escaping @MainActor () -> Bool
    ) async {
        for _ in 0..<400 where !condition() {
            await Task.yield()
        }
    }
}

@MainActor
final class RendererWriteProbe: SwiftUIRendererObserving {
    struct Record: Equatable {
        let targetID: TargetID
        let declarationIndex: Int
        let phase: SwiftUIRendererWritePhase
        let batchOffset: Duration?
        let timestamp: ContinuousClock.Instant
    }

    private(set) var records: [Record] = []

    func rendererDidWrite(
        targetID: TargetID,
        declarationIndex: Int,
        phase: SwiftUIRendererWritePhase,
        batchOffset: Duration?
    ) {
        records.append(
            Record(
                targetID: targetID,
                declarationIndex: declarationIndex,
                phase: phase,
                batchOffset: batchOffset,
                timestamp: ContinuousClock().now
            )
        )
    }
}
