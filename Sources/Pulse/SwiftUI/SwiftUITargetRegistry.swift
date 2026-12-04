import Foundation

/// 마운트된 SwiftUI Target을 TargetID로 찾고, 재생 슬롯을 가진 `PlaybackCoordinator`를 둡니다.
///
/// Store는 약하게 참조하므로 등록이 Target 생명주기를 늘리지 않습니다. 같은 TargetID로
/// 여러 Store가 마운트되면 모두 같은 재생의 값을 그립니다.
@MainActor
final class SwiftUITargetRegistry {
    static let shared = SwiftUITargetRegistry()

    /// TargetID마다 재생 슬롯 하나를 둡니다.
    let coordinator = PlaybackCoordinator()

    private var mounted: [TargetID: [ObjectIdentifier: WeakSwiftUITargetStore]] = [:]

    /// 지금 마운트된 Target의 ID입니다.
    var mountedTargetIDs: Set<TargetID> {
        Set(mounted.keys.filter { !stores(for: $0).isEmpty })
    }

    /// `.pulseTarget`이 나타날 때 부릅니다.
    func mount(_ store: SwiftUITargetStore) {
        store.mountCount += 1
        mounted[store.id, default: [:]][ObjectIdentifier(store)] = WeakSwiftUITargetStore(store)
        store.refresh(owner: coordinator.owner(of: store.id))
    }

    /// `.pulseTarget`이 사라질 때 부릅니다. 그 ID로 마운트된 Store가 더 없으면 슬롯을 비웁니다.
    func unmount(_ store: SwiftUITargetStore) {
        store.mountCount = max(store.mountCount - 1, 0)
        guard store.mountCount == 0 else {
            return
        }

        mounted[store.id]?.removeValue(forKey: ObjectIdentifier(store))
        guard stores(for: store.id).isEmpty else {
            return
        }

        mounted.removeValue(forKey: store.id)
        coordinator.release(store.id)
        store.refresh(owner: nil)
    }

    /// 선언을 컴파일해 재생을 시작합니다. 원점에 필요한 Target은 지금 마운트된 Target입니다.
    ///
    /// 컴파일할 수 없는 선언은 디버그 환경에서 개발 오류로 보고하고, 이미 취소된 재생을 돌려줍니다.
    func play(_ definition: PlaybackDefinitionSnapshot, caller: StaticString) -> PulsePlayback {
        let plan: MotionPlan
        do {
            plan = try MotionPlan.compile(definition)
        } catch {
            assertionFailure("\(caller) failed: \(error)")
            let playback = PulsePlayback(plan: MotionPlan(tracks: [:], duration: .zero), required: [])
            playback.cancel()
            return playback
        }

        // .ignore로 선언한 Pulse의 Target이 재생 중이면 새 재생을 시작하지 않고 지금 재생을 돌려줍니다.
        for target in definition.ignoringTargets.sorted(by: { $0.rawValue < $1.rawValue }) {
            if let current = coordinator.owner(of: target), current.isFrameDriving {
                return current
            }
        }

        let targetIDs = plan.targetIDs
        let playback = coordinator.start(plan, mounted: mountedTargetIDs)
        playback.onStateChange = { [weak self] _ in
            // body 안의 프레임 처리에서 불릴 수 있으므로 관찰 값 갱신은 다음 런루프로 미룹니다.
            Task { @MainActor in
                self?.refresh(targetIDs)
            }
        }
        playback.onHaptic = { [weak self] haptic, target in
            // 프레임 처리 중에 불리므로 다음 런루프에서 그 Target의 View 하나에 요청합니다.
            Task { @MainActor in
                self?.stores(for: target).first?.requestHaptic(haptic)
            }
        }
        refresh(targetIDs)
        return playback
    }

    /// Target 하나를 소유 재생에서 빼고 슬롯을 비웁니다.
    func cancel(_ target: TargetID) {
        coordinator.release(target)
        refresh([target])
    }

    /// Target이 지금 재생 중(armed · running)인지입니다.
    func isPlaying(_ target: TargetID) -> Bool {
        coordinator.owner(of: target)?.isFrameDriving ?? false
    }

    private func refresh(_ targets: Set<TargetID>) {
        for target in targets {
            let owner = coordinator.owner(of: target)
            for store in stores(for: target) {
                store.refresh(owner: owner)
            }
        }
    }

    private func stores(for target: TargetID) -> [SwiftUITargetStore] {
        mounted[target]?.values.compactMap(\.store) ?? []
    }
}

@MainActor
private final class WeakSwiftUITargetStore {
    weak var store: SwiftUITargetStore?

    init(_ store: SwiftUITargetStore) {
        self.store = store
    }
}
