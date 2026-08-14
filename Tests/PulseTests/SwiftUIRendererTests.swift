import Testing

@testable import Pulse

struct SwiftUIRendererTests {
    @Test("Renderer는 모든 Target의 첫 시작값을 Identity 기준으로 Prime한다")
    @MainActor
    func rendererPrimesEveryTargetFromIdentity() throws {
        let first = makeStore(
            id: "first",
            values: MotionValues(opacity: 0.4, scale: 2)
        )
        let second = makeStore(
            id: "second",
            values: MotionValues(translateX: 80, translateY: 40)
        )
        let timeline = Timeline {
            parallel {
                Pulse(target: first.id) {
                    Motion(
                        properties: [
                            .opacity(from: 0.1, to: 0.9),
                            .scale(from: 0.8, to: 1),
                        ],
                        easing: .bezier(.out),
                        duration: 0.2
                    )
                }
                Pulse(target: second.id) {
                    Motion(
                        properties: [.translateY(from: 16, to: 0)],
                        easing: .spring(.basic)
                    )
                }
            }
        }
        let context = try makeContext(
            definition: PlaybackDefinitionSnapshot(timeline: timeline),
            stores: [first, second]
        )

        try SwiftUIRenderer().prime(
            plan: context.plan,
            session: context.session,
            registry: context.registry
        )

        #expect(first.values == MotionValues(opacity: 0.1, scale: 0.8))
        #expect(second.values == MotionValues(translateY: 16))
    }

    @Test("Renderer는 첫 Motion과 후속 Motion의 끝값을 선언 순서대로 적용한다")
    @MainActor
    func rendererAppliesFirstAndFollowingMotionBoundaries() throws {
        let store = makeStore(id: "hero")
        let pulse = Pulse(target: store.id) {
            Motion(
                properties: [.opacity(from: 0, to: 0.8)],
                easing: .bezier(.out),
                duration: 0.2
            )
            Motion(
                properties: [.scale(from: 0.9, to: 1)],
                easing: .spring(.basic)
            )
        }
        let context = try makeContext(
            definition: PlaybackDefinitionSnapshot(pulse: pulse),
            stores: [store]
        )
        let renderer = SwiftUIRenderer()

        try renderer.prime(
            plan: context.plan,
            session: context.session,
            registry: context.registry
        )
        renderer.render(
            context.plan.startBatches[0],
            session: context.session,
            registry: context.registry
        )

        #expect(store.values == MotionValues(opacity: 0.8))

        renderer.render(
            context.plan.startBatches[1],
            session: context.session,
            registry: context.registry
        )

        #expect(store.values == MotionValues(opacity: 0.8, scale: 1))
    }

    @Test("Prime 검증 중 오래된 Lease를 발견하면 어떤 Target 값도 기록하지 않는다")
    @MainActor
    func staleLeasePreventsPartialPrime() throws {
        let first = makeStore(
            id: "a-first",
            values: MotionValues(opacity: 0.4)
        )
        let second = makeStore(
            id: "b-second",
            values: MotionValues(opacity: 0.6)
        )
        let oldTimeline = Timeline {
            parallel {
                Pulse(target: first.id) { opacityMotion(from: 0, to: 1) }
                Pulse(target: second.id) { opacityMotion(from: 0, to: 1) }
            }
        }
        let context = try makeContext(
            definition: PlaybackDefinitionSnapshot(timeline: oldTimeline),
            stores: [first, second]
        )
        let latestPlan = try PlaybackPlanCompiler.compile(
            PlaybackDefinitionSnapshot(
                pulse: Pulse(target: second.id) {
                    opacityMotion(from: 0.2, to: 0.8)
                }
            )
        )
        let latestBindings = try TargetBindingResolver().resolve(
            plan: latestPlan,
            snapshot: bindingSnapshot(stores: [second])
        )
        _ = try context.registry.register(
            plan: latestPlan,
            bindings: latestBindings
        )

        #expect(throws: SwiftUIRendererError.missingLease(second.id)) {
            try SwiftUIRenderer().prime(
                plan: context.plan,
                session: context.session,
                registry: context.registry
            )
        }
        #expect(first.values == MotionValues(opacity: 0.4))
        #expect(second.values == MotionValues(opacity: 0.6))
    }

    @MainActor
    private func makeContext(
        definition: PlaybackDefinitionSnapshot,
        stores: [SwiftUITargetStore]
    ) throws -> (
        plan: CompiledPlaybackPlan,
        session: PlaybackSession,
        registry: PlaybackSessionRegistry
    ) {
        let plan = try PlaybackPlanCompiler.compile(definition)
        let bindings = try TargetBindingResolver().resolve(
            plan: plan,
            snapshot: bindingSnapshot(stores: stores)
        )
        let registry = PlaybackSessionRegistry()
        let session = try registry.register(plan: plan, bindings: bindings)
        return (plan, session, registry)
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
        values: MotionValues = MotionValues()
    ) -> SwiftUITargetStore {
        SwiftUITargetStore(id: TargetID(id), values: values)
    }

    private func opacityMotion(from: Double, to: Double) -> Motion {
        Motion(
            properties: [.opacity(from: from, to: to)],
            easing: .bezier(.out),
            duration: 0.2
        )
    }
}
