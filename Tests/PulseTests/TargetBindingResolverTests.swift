import Testing
@testable import Pulse

struct TargetBindingResolverTests {
    @Test("Binding이 없으면 Plan 전체를 거절한다")
    @MainActor
    func missingBindingRejectsResolution() throws {
        let plan = try makePlan(targetIDs: ["hero"])
        let snapshot = TargetBindingSnapshot(entries: [])

        #expect(throws: TargetBindingResolutionError.missingBinding(
            TargetID("hero")
        )) {
            try TargetBindingResolver().resolve(
                plan: plan,
                snapshot: snapshot
            )
        }
    }

    @Test("해제된 Store는 강하게 붙잡지 않고 오류로 반환한다")
    @MainActor
    func releasedStoreRejectsResolutionWithoutRetainingTarget() throws {
        let plan = try makePlan(targetIDs: ["hero"])
        var store: TestPlaybackTargetStore? = TestPlaybackTargetStore(id: "hero")
        weak let weakStore = store
        let snapshot = TargetBindingSnapshot(
            entries: [
                .init(targetID: TargetID("hero"), store: store),
            ]
        )

        store = nil

        #expect(weakStore == nil)
        #expect(throws: TargetBindingResolutionError.releasedTarget(
            TargetID("hero")
        )) {
            try TargetBindingResolver().resolve(
                plan: plan,
                snapshot: snapshot
            )
        }
    }

    @Test("Binding ID와 Store ID가 다르면 오류를 보존한다")
    @MainActor
    func targetIDMismatchRejectsResolution() throws {
        let plan = try makePlan(targetIDs: ["hero"])
        let store = TestPlaybackTargetStore(id: "other")
        let snapshot = TargetBindingSnapshot(
            entries: [
                .init(targetID: TargetID("hero"), store: store),
            ]
        )

        #expect(throws: TargetBindingResolutionError.targetIDMismatch(
            binding: TargetID("hero"),
            store: TargetID("other")
        )) {
            try TargetBindingResolver().resolve(
                plan: plan,
                snapshot: snapshot
            )
        }
    }

    @Test("같은 ID를 사용하는 서로 다른 Store를 거절한다")
    @MainActor
    func ambiguousStoresRejectResolution() throws {
        let plan = try makePlan(targetIDs: ["hero"])
        let first = TestPlaybackTargetStore(id: "hero")
        let second = TestPlaybackTargetStore(id: "hero")
        let snapshot = TargetBindingSnapshot(
            entries: [
                .init(targetID: TargetID("hero"), store: first),
                .init(targetID: TargetID("hero"), store: second),
            ]
        )

        #expect(throws: TargetBindingResolutionError.ambiguousBinding(
            TargetID("hero")
        )) {
            try TargetBindingResolver().resolve(
                plan: plan,
                snapshot: snapshot
            )
        }
    }

    @Test("같은 Store의 반복 Binding은 하나로 정규화한다")
    @MainActor
    func repeatedStoreBindingIsNormalized() throws {
        let plan = try makePlan(targetIDs: ["hero"])
        let store = TestPlaybackTargetStore(id: "hero")
        let snapshot = TargetBindingSnapshot(
            entries: [
                .init(targetID: TargetID("hero"), store: store),
                .init(targetID: TargetID("hero"), store: store),
            ]
        )

        let bindings = try TargetBindingResolver().resolve(
            plan: plan,
            snapshot: snapshot
        )

        #expect(bindings.targetIDs == [TargetID("hero")])
        #expect(bindings.store(for: TargetID("hero")) === store)
    }

    @Test("Plan에 없는 Binding은 결과에서 제외한다")
    @MainActor
    func extraBindingsAreIgnored() throws {
        let plan = try makePlan(targetIDs: ["hero"])
        let hero = TestPlaybackTargetStore(id: "hero")
        let extra = TestPlaybackTargetStore(id: "extra")
        let snapshot = TargetBindingSnapshot(
            entries: [
                .init(targetID: TargetID("hero"), store: hero),
                .init(targetID: TargetID("extra"), store: extra),
            ]
        )

        let bindings = try TargetBindingResolver().resolve(
            plan: plan,
            snapshot: snapshot
        )

        #expect(bindings.targetIDs == [TargetID("hero")])
        #expect(bindings.store(for: TargetID("extra")) == nil)
    }

    @Test("Definition과 Binding Snapshot은 Target 객체 참조를 분리한다")
    @MainActor
    func definitionAndBindingSnapshotsStaySeparated() throws {
        var target: PulseTarget? = PulseTarget(id: "hero")
        let pulse = Pulse(target: target!) {
            motion()
        }
        let definition = PlaybackDefinitionSnapshot(pulse: pulse)
        let plan = try PlaybackPlanCompiler.compile(definition)
        let binding = TargetBindingSnapshot(pulse: pulse)

        #expect(plan.targetIDs == [TargetID("hero")])
        #expect(binding.entries.count == 1)

        target = nil

        #expect(throws: TargetBindingResolutionError.releasedTarget(
            TargetID("hero")
        )) {
            try TargetBindingResolver().resolve(
                plan: plan,
                snapshot: binding
            )
        }
    }

    private func makePlan(targetIDs: [String]) throws -> CompiledPlaybackPlan {
        let nodes = targetIDs.map { targetID in
            TimelineNode.pulse(
                Pulse(target: TargetID(targetID)) {
                    motion()
                }
            )
        }
        let timeline = Timeline {
            TimelineNode.parallel(nodes)
        }

        return try timeline.makeCompiledPlaybackPlan()
    }

    private func motion() -> Motion {
        Motion(
            properties: [.opacity(from: 0, to: 1)],
            easing: .bezier(.ease),
            duration: 0.1
        )
    }
}

@MainActor
final class TestPlaybackTargetStore: PlaybackTargetStore {
    let id: TargetID
    private(set) var activeLease: TargetLease?

    init(id: String) {
        self.id = TargetID(id)
    }

    func assignLease(_ lease: TargetLease) {
        precondition(lease.targetID == id)
        activeLease = lease
    }

    @discardableResult
    func releaseLease(ifMatching lease: TargetLease) -> Bool {
        guard activeLease == lease else {
            return false
        }

        activeLease = nil
        return true
    }
}
