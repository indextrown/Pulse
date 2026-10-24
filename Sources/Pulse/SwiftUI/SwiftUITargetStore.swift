import Observation
import SwiftUI

/// SwiftUI Target이 현재 표시 계층에 연결된 상태입니다.
enum TargetPresentationState: Equatable {
    case unmounted
    case mountedWaitingForFrame
    case ready
}

/// SwiftUI View에 적용할 값과 Target의 현재 재생 소유권을 보관합니다.
///
/// Store는 Player, Session 또는 Scheduler를 강하게 소유하지 않습니다. Legacy Runtime을
/// 유지하는 동안에만 활성 Legacy Session을 약하게 참조하며, Runtime V2의 소유권은
/// 값 타입인 `TargetLease`로 표현합니다.
@MainActor
@Observable
final class SwiftUITargetStore: PlaybackTargetStore, PulsePlaybackTarget {
    let id: TargetID

    /// `Pulse`가 이 Store를 다시 찾을 때 쓰는 값 토큰입니다.
    @ObservationIgnored
    let binding = PulseTargetBinding()
    private(set) var values: MotionValues

    @ObservationIgnored
    let requiresInitialPresentationBarrier: Bool

    @ObservationIgnored
    private(set) var activeLease: TargetLease?

    @ObservationIgnored
    private weak var activeSession: (any PulsePlaybackSession)?

    @ObservationIgnored
    private var isReadyForPlayback: Bool

    @ObservationIgnored
    private var readyForPlaybackAction: (@MainActor () -> Void)?

    @ObservationIgnored
    private(set) var presentationState = TargetPresentationState.unmounted

    @ObservationIgnored
    private var mountTokens: Set<TargetMountToken> = []

    init(
        id: TargetID,
        values: MotionValues,
        waitsForInitialPresentation: Bool = false
    ) {
        self.id = id
        self.values = values
        self.requiresInitialPresentationBarrier = waitsForInitialPresentation
        isReadyForPlayback = !waitsForInitialPresentation
        SwiftUITargetRegistry.shared.register(self)
    }

    func assignLease(_ lease: TargetLease) {
        precondition(lease.targetID == id, "A TargetLease must match its Store ID.")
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

    func performWhenReadyForPlayback(
        _ action: @escaping @MainActor () -> Void
    ) {
        guard !isReadyForPlayback else {
            action()
            return
        }

        readyForPlaybackAction = action
    }

    func markReadyForPlayback() {
        guard !isReadyForPlayback else {
            return
        }

        isReadyForPlayback = true

        let action = readyForPlaybackAction
        readyForPlaybackAction = nil
        action?()
    }

    /// Adapter Mount를 기록하고 Frame Boundary가 필요한지 반환합니다.
    @discardableResult
    func mount(
        token: TargetMountToken,
        requiresFrameBoundary: Bool
    ) -> Bool {
        let wasUnmounted = mountTokens.isEmpty
        mountTokens.insert(token)

        guard requiresFrameBoundary else {
            presentationState = .ready
            return false
        }

        if wasUnmounted {
            presentationState = .mountedWaitingForFrame
        }

        return presentationState != .ready
    }

    /// Adapter Unmount를 기록하고 마지막 연결이 제거됐는지 반환합니다.
    @discardableResult
    func unmount(token: TargetMountToken) -> Bool {
        mountTokens.remove(token)

        guard mountTokens.isEmpty else {
            return false
        }

        presentationState = .unmounted
        return true
    }

    /// Batch가 Snapshot한 Mount 중 하나가 여전히 유효할 때만 Ready로 전이합니다.
    @discardableResult
    func markPresentationReady(
        ifMountedWithAny tokens: Set<TargetMountToken>
    ) -> Bool {
        guard presentationState == .mountedWaitingForFrame,
            !mountTokens.isDisjoint(with: tokens)
        else {
            return false
        }

        presentationState = .ready
        return true
    }

    func reset(using motion: Motion) {
        applyWithoutAnimation { values in
            values = MotionValues()
            values.applyStartValues(of: motion)
        }
    }

    func applyStartValues(of motion: Motion) {
        applyWithoutAnimation { values in
            values.applyStartValues(of: motion)
        }
    }

    func applyEndValues(of motion: Motion) {
        values.applyEndValues(of: motion)
    }

    /// Renderer가 한 Motion 경계에서 완성한 값을 한 번에 기록합니다.
    func setValues(_ values: MotionValues) {
        self.values = values
    }

    func activate(_ session: any PulsePlaybackSession) {
        guard activeSession !== session else {
            return
        }

        activeSession?.cancel(target: id)
        readyForPlaybackAction = nil
        activeSession = session
    }

    func cancel() {
        activeSession?.cancel(target: id)
        readyForPlaybackAction = nil
    }

    var isPlaying: Bool {
        activeSession?.isPlaying(target: id) ?? false
    }

    private func applyWithoutAnimation(_ update: (inout MotionValues) -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            update(&values)
        }
    }
}
