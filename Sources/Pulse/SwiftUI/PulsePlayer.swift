//
//  PulsePlayer.swift
//  Pulse
//
//  Created by 김동현 on 8/8/26.
//

import Combine
import SwiftUI

/// SwiftUI에서 Pulse를 적용할 식별 가능한 상태 대상입니다.
///
/// `PulseTarget`은 `TargetID`와 해당 Target의 `MotionValues`를 함께 보관합니다.
/// View에는 `motionValues(_:)`로 `values`를 적용하고, 재생은 `PulsePlayer`에 맡깁니다.
@MainActor
public final class PulseTarget: ObservableObject {
    /// Player가 Target을 구분하는 안정적인 식별자입니다.
    public let id: TargetID

    /// 현재 View에 적용할 Motion 값입니다.
    @Published public private(set) var values: MotionValues

    /// 새로운 SwiftUI 재생 대상을 만듭니다.
    ///
    /// - Parameters:
    ///   - id: Pulse가 연결할 대상 식별자입니다.
    ///   - values: 재생 전 View에 적용할 초기 값입니다. 기본값은 Identity 값입니다.
    public init(id: TargetID, values: MotionValues = MotionValues()) {
        self.id = id
        self.values = values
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

    private func applyWithoutAnimation(_ update: (inout MotionValues) -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            update(&values)
        }
    }
}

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
public final class PulsePlayer: ObservableObject {
    private var playbackTasks: [TargetID: Task<Void, Never>] = [:]
    private var playbackIDs: [TargetID: UUID] = [:]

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
        guard pulse.target == target.id else {
            throw PulsePlayerError.targetMismatch(
                pulseTarget: pulse.target,
                target: target.id
            )
        }

        let schedule = try pulse.makeSchedule()

        cancel(target: target.id)

        guard let firstMotion = schedule.motions.first else {
            return
        }

        target.reset(using: firstMotion.motion)

        let playbackID = UUID()
        playbackIDs[target.id] = playbackID

        playbackTasks[target.id] = Task { @MainActor [weak self, weak target] in
            guard let self, let target else {
                return
            }

            await run(schedule, on: target, playbackID: playbackID)
        }
    }

    /// Target에서 아직 적용하지 않은 Motion을 취소합니다.
    ///
    /// 이미 View에 적용한 `MotionValues`는 유지합니다.
    public func cancel(target: TargetID) {
        playbackTasks.removeValue(forKey: target)?.cancel()
        playbackIDs.removeValue(forKey: target)
    }

    /// Target이 아직 재생 중인지 반환합니다.
    public func isPlaying(target: TargetID) -> Bool {
        playbackTasks[target] != nil
    }

    private func run(
        _ schedule: PulseSchedule,
        on target: PulseTarget,
        playbackID: UUID
    ) async {
        var previousEndTime: TimeInterval = 0

        for (index, resolvedMotion) in schedule.motions.enumerated() {
            let waitTime = resolvedMotion.startTime - previousEndTime

            guard await wait(for: waitTime), isCurrent(playbackID, for: target.id) else {
                return
            }

            if index > 0 {
                target.applyStartValues(of: resolvedMotion.motion)
            }

            withAnimation(resolvedMotion.motion.swiftUIAnimation) {
                target.applyEndValues(of: resolvedMotion.motion)
            }

            guard await wait(for: resolvedMotion.duration), isCurrent(playbackID, for: target.id) else {
                return
            }

            previousEndTime = resolvedMotion.endTime
        }

        finish(playbackID, for: target.id)
    }

    private func wait(for duration: TimeInterval) async -> Bool {
        guard duration > 0 else { return true }

        do {
            try await Task.sleep(for: .seconds(duration))
            return true
        } catch {
            return false
        }
    }

    private func isCurrent(_ playbackID: UUID, for target: TargetID) -> Bool {
        playbackIDs[target] == playbackID
    }

    private func finish(_ playbackID: UUID, for target: TargetID) {
        guard isCurrent(playbackID, for: target) else {
            return
        }

        playbackTasks.removeValue(forKey: target)
        playbackIDs.removeValue(forKey: target)
    }
}
