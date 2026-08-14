//
//  PulsePlayer.swift
//  Pulse
//
//  Created by 김동현 on 8/8/26.
//

import SwiftUI

/// Pulse와 PulseTarget의 식별자가 일치하지 않을 때 발생하는 오류입니다.
public enum PulsePlayerError: Error, Equatable {
    /// 재생하려는 Pulse의 대상과 SwiftUI 대상이 다릅니다.
    case targetMismatch(pulseTarget: TargetID, target: TargetID)
}

/// SwiftUI Target에서 Pulse를 재생하고 취소합니다.
///
/// 같은 Target에 다시 `play(_:on:)`을 호출하면 이전 재생은 취소됩니다. 새 재생은 첫
/// Motion의 시작값부터 다시 시작합니다. `cancel(target:)`은 아직 적용하지 않은 Motion을
/// 멈추고 현재 값을 초기화하지 않습니다.
@MainActor
public final class PulsePlayer {
    private var legacySession: MotionPlaybackSession?
    private var targetReferences: [TargetID: PulsePlayerTargetReference] = [:]

    /// 새로운 Player를 만듭니다.
    public init() {}

    /// Pulse를 Target에 재생합니다.
    ///
    /// 같은 Target이 이미 재생 중이면 이전 재생을 취소하고 새 Pulse를 처음부터 시작합니다.
    ///
    /// - Parameters:
    ///   - pulse: 순차 재생할 Motion 묶음입니다.
    ///   - target: Pulse의 `TargetID`와 일치하는 SwiftUI 대상입니다.
    /// - Throws: Pulse 시간표를 만들 수 없거나 Target 식별자가 다를 때 오류를 던집니다.
    public func play(_ pulse: Pulse, on target: PulseTarget) throws {
        try play(pulse, on: target.resolvedStorage)
    }

    func play(_ pulse: Pulse, on target: SwiftUITargetStore) throws {
        guard pulse.target == target.id else {
            throw PulsePlayerError.targetMismatch(
                pulseTarget: pulse.target,
                target: target.id
            )
        }

        targetReferences[target.id] = PulsePlayerTargetReference(store: target)

        try PlaybackRuntimeSelector.run(
            legacy: {
                let schedule = try pulse.makeSchedule()
                let motions = schedule.motions.map {
                    PlaybackTrackMotion(
                        motion: $0.motion,
                        startTime: $0.startTime,
                        duration: $0.duration
                    )
                }
                let session = legacySession ?? MotionPlaybackSession()
                legacySession = session
                session.play(motions, on: target)
            },
            runtimeV2: {
                do {
                    _ = try PlaybackRuntime.shared.play(
                        definition: PlaybackDefinitionSnapshot(pulse: pulse),
                        bindings: TargetBindingSnapshot(
                            entries: [
                                .init(targetID: pulse.target, store: target),
                            ]
                        )
                    )
                } catch PlaybackRuntimeError.compilation(
                    .invalidMotion(_, let scheduleError)
                ) {
                    throw scheduleError
                }
            }
        )
    }

    /// Target에서 아직 적용하지 않은 Motion을 취소합니다.
    ///
    /// 이미 View에 적용한 `MotionValues`는 유지합니다.
    public func cancel(target: TargetID) {
        if let store = targetReferences[target]?.store {
            PlaybackRuntime.shared.cancel(target: store)
        }
        legacySession?.cancel(target: target)
        targetReferences.removeValue(forKey: target)
    }

    /// Target이 아직 재생 중인지 반환합니다.
    public func isPlaying(target: TargetID) -> Bool {
        if let store = targetReferences[target]?.store,
           PlaybackRuntime.shared.isPlaying(target: store) {
            return true
        }

        let isLegacyPlaying = legacySession?.isPlaying(target: target) ?? false

        if !isLegacyPlaying {
            targetReferences.removeValue(forKey: target)
        }

        return isLegacyPlaying
    }
}

@MainActor
private final class PulsePlayerTargetReference {
    private(set) weak var store: SwiftUITargetStore?

    init(store: SwiftUITargetStore) {
        self.store = store
    }
}
