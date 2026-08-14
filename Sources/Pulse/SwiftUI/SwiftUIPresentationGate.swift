import Foundation

/// Presentation을 기다리는 동안 Target Store가 해제된 경우입니다.
enum SwiftUIPresentationGateError: Error, Equatable {
    case releasedTarget(TargetID)
}

/// SwiftUI Target의 Mount 상태와 최초 재생 시작을 표시 주기 단위로 동기화합니다.
///
/// Gate는 Motion 값을 변경하지 않습니다. 같은 표시 주기에 Mount된 Target을 하나의
/// Batch로 묶고, Container Transition 또는 공유 Frame Boundary에서 준비 신호를
/// 기다리는 Session에 전달합니다.
@MainActor
final class SwiftUIPresentationGate {
    static let shared = SwiftUIPresentationGate(
        frameBoundaryProvider: SystemSwiftUIFrameBoundaryProvider(),
        containerTransitionProvider:
            SystemSwiftUIContainerTransitionProvider()
    )

    private struct PendingTarget {
        let storeReference: WeakSwiftUITargetStoreReference
        var mountTokens: Set<TargetMountToken>
    }

    private struct ReadinessWaiter {
        var readiness: PlaybackReadiness<PresentationTargetKey>
        let continuation: CheckedContinuation<Void, any Error>
    }

    private let frameBoundaryProvider: any SwiftUIFrameBoundaryProvider
    private let containerTransitionProvider: any SwiftUIContainerTransitionProvider
    private var storeReferences: [PresentationTargetKey: WeakSwiftUITargetStoreReference] = [:]
    private var pendingTargets: [PresentationTargetKey: PendingTarget] = [:]
    private var readyTargets: Set<PresentationTargetKey> = []
    private var waiterIDsByTarget: [PresentationTargetKey: Set<UUID>] = [:]
    private var waitersByID: [UUID: ReadinessWaiter] = [:]
    private var inFlightPresentationTask: Task<Void, Never>?

    init(
        frameBoundaryProvider: any SwiftUIFrameBoundaryProvider,
        containerTransitionProvider: any SwiftUIContainerTransitionProvider =
            UnavailableSwiftUIContainerTransitionProvider()
    ) {
        self.frameBoundaryProvider = frameBoundaryProvider
        self.containerTransitionProvider = containerTransitionProvider
    }

    /// Store를 강하게 보관하지 않는 Presentation 식별자로 변환합니다.
    func presentationKey(for store: SwiftUITargetStore) -> PresentationTargetKey {
        let key = PresentationTargetKey(store: store)
        storeReferences[key] = WeakSwiftUITargetStoreReference(store: store)
        return key
    }

    /// Adapter의 Mount를 등록하고 필요한 경우 공유 Presentation Batch에 추가합니다.
    func mount(
        store: SwiftUITargetStore,
        token: TargetMountToken,
        requiresFrameBoundary: Bool
    ) {
        pruneReleasedTargets()

        let key = presentationKey(for: store)
        let requiresFrame = store.mount(
            token: token,
            requiresFrameBoundary: requiresFrameBoundary
        )

        guard requiresFrame else {
            readyTargets.insert(key)
            pendingTargets.removeValue(forKey: key)
            notifyReady(key)
            return
        }

        readyTargets.remove(key)

        if pendingTargets[key] == nil {
            pendingTargets[key] = PendingTarget(
                storeReference: WeakSwiftUITargetStoreReference(store: store),
                mountTokens: []
            )
        }

        pendingTargets[key]?.mountTokens.insert(token)
        startPresentationTaskIfNeeded()
    }

    /// Adapter의 Unmount를 등록하고 마지막 연결이 사라지면 Ready 상태를 초기화합니다.
    func unmount(store: SwiftUITargetStore, token: TargetMountToken) {
        pruneReleasedTargets()

        let key = presentationKey(for: store)
        let isFullyUnmounted = store.unmount(token: token)

        pendingTargets[key]?.mountTokens.remove(token)
        if pendingTargets[key]?.mountTokens.isEmpty == true {
            pendingTargets.removeValue(forKey: key)
        }

        guard isFullyUnmounted else {
            return
        }

        readyTargets.remove(key)
    }

    /// 모든 Store가 현재 Mount 주기에서 준비될 때까지 기다립니다.
    ///
    /// 재생 요청이 Mount보다 먼저 도착해도 대기를 등록할 수 있습니다. 호출 Task가
    /// 취소되면 Waiter를 제거하고 `CancellationError`를 전달합니다.
    func awaitReady(for keys: Set<PresentationTargetKey>) async throws {
        try Task.checkCancellation()
        pruneReleasedTargets()

        for key in keys where storeReferences[key]?.store == nil {
            throw SwiftUIPresentationGateError.releasedTarget(key.targetID)
        }

        let pendingKeys = keys.subtracting(readyTargets)

        guard !pendingKeys.isEmpty else {
            return
        }

        let waiterID = UUID()

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<Void, any Error>) in
                guard !Task.isCancelled else {
                    continuation.resume(throwing: CancellationError())
                    return
                }

                let waiter = ReadinessWaiter(
                    readiness: PlaybackReadiness(targets: pendingKeys),
                    continuation: continuation
                )
                waitersByID[waiterID] = waiter

                for key in pendingKeys {
                    waiterIDsByTarget[key, default: []].insert(waiterID)
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelWaiter(waiterID)
            }
        }
    }

    var pendingTargetCount: Int {
        pendingTargets.count
    }

    var readyTargetCount: Int {
        readyTargets.count
    }

    var readinessWaiterCount: Int {
        waitersByID.count
    }

    var hasInFlightPresentationBatch: Bool {
        inFlightPresentationTask != nil
    }

    private func startPresentationTaskIfNeeded() {
        guard inFlightPresentationTask == nil, !pendingTargets.isEmpty else {
            return
        }

        inFlightPresentationTask = Task { @MainActor [weak self] in
            await self?.processNextPresentationBatch()
        }
    }

    private func processNextPresentationBatch() async {
        let batch = pendingTargets
        pendingTargets.removeAll(keepingCapacity: true)

        let transitionStart =
            await containerTransitionProvider.awaitActiveTransitionStart()

        if transitionStart == .unavailable {
            await frameBoundaryProvider.nextFrame()
        }

        for (key, pendingTarget) in batch {
            guard let store = pendingTarget.storeReference.store,
                store.markPresentationReady(
                    ifMountedWithAny: pendingTarget.mountTokens
                )
            else {
                continue
            }

            readyTargets.insert(key)
            notifyReady(key)
        }

        pruneReleasedTargets()
        inFlightPresentationTask = nil
        startPresentationTaskIfNeeded()
    }

    private func notifyReady(_ key: PresentationTargetKey) {
        let waiterIDs = waiterIDsByTarget.removeValue(forKey: key) ?? []

        for waiterID in waiterIDs {
            guard var waiter = waitersByID[waiterID] else {
                continue
            }

            let isReady = waiter.readiness.markReady(key)

            guard isReady else {
                waitersByID[waiterID] = waiter
                continue
            }

            waitersByID.removeValue(forKey: waiterID)
            removeWaiterID(waiterID, from: waiter.readiness.remainingTargets)
            waiter.continuation.resume()
        }
    }

    private func cancelWaiter(_ waiterID: UUID) {
        guard let waiter = waitersByID.removeValue(forKey: waiterID) else {
            return
        }

        removeWaiterID(waiterID, from: waiter.readiness.remainingTargets)
        waiter.continuation.resume(throwing: CancellationError())
    }

    private func pruneReleasedTargets() {
        let releasedKeys = storeReferences.compactMap { key, reference in
            reference.store == nil ? key : nil
        }

        for key in releasedKeys {
            storeReferences.removeValue(forKey: key)
            pendingTargets.removeValue(forKey: key)
            readyTargets.remove(key)
            failWaiters(
                waitingFor: key,
                error: SwiftUIPresentationGateError.releasedTarget(key.targetID)
            )
        }
    }

    private func failWaiters(
        waitingFor key: PresentationTargetKey,
        error: any Error
    ) {
        let waiterIDs = waiterIDsByTarget.removeValue(forKey: key) ?? []

        for waiterID in waiterIDs {
            guard let waiter = waitersByID.removeValue(forKey: waiterID) else {
                continue
            }

            removeWaiterID(waiterID, from: waiter.readiness.remainingTargets)
            waiter.continuation.resume(throwing: error)
        }
    }

    private func removeWaiterID(
        _ waiterID: UUID,
        from targets: Set<PresentationTargetKey>
    ) {
        for target in targets {
            waiterIDsByTarget[target]?.remove(waiterID)

            if waiterIDsByTarget[target]?.isEmpty == true {
                waiterIDsByTarget.removeValue(forKey: target)
            }
        }
    }
}

/// Gate가 Target Store의 SwiftUI 생명주기를 연장하지 않도록 약하게 참조합니다.
@MainActor
private final class WeakSwiftUITargetStoreReference {
    private(set) weak var store: SwiftUITargetStore?

    init(store: SwiftUITargetStore) {
        self.store = store
    }
}
