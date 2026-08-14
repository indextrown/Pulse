import Observation
import SwiftUI

/// SwiftUI View에 적용할 값과 Target의 현재 재생 소유권을 보관합니다.
///
/// Store는 Player, Session 또는 Scheduler를 강하게 소유하지 않습니다. Legacy Runtime을
/// 유지하는 동안에만 활성 Legacy Session을 약하게 참조하며, Runtime V2의 소유권은
/// 값 타입인 `TargetLease`로 표현합니다.
@MainActor
@Observable
final class SwiftUITargetStore: PlaybackTargetStore, PulsePlaybackTarget {
    let id: TargetID
    private(set) var values: MotionValues

    @ObservationIgnored
    private(set) var activeLease: TargetLease?

    @ObservationIgnored
    private weak var activeSession: (any PulsePlaybackSession)?

    @ObservationIgnored
    private var isReadyForPlayback: Bool

    @ObservationIgnored
    private var readyForPlaybackAction: (@MainActor () -> Void)?

    init(
        id: TargetID,
        values: MotionValues,
        waitsForInitialPresentation: Bool = false
    ) {
        self.id = id
        self.values = values
        isReadyForPlayback = !waitsForInitialPresentation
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
