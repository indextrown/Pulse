import SwiftUI

/// Runtime V2가 Motion 경계의 값을 플랫폼 Target에 기록하는 계약입니다.
@MainActor
protocol PlaybackRenderer: AnyObject {
    func prime(
        plan: CompiledPlaybackPlan,
        session: PlaybackSession,
        registry: PlaybackSessionRegistry
    ) throws

    func render(
        _ batch: PlaybackStartBatch,
        session: PlaybackSession,
        registry: PlaybackSessionRegistry
    )
}

/// SwiftUI Renderer가 기록한 Motion 경계를 구분합니다.
enum SwiftUIRendererWritePhase: Equatable {
    case prime
    case start
    case end
}

/// 테스트와 수동 계측에서 Renderer 상태 쓰기를 관찰하는 내부 Hook입니다.
@MainActor
protocol SwiftUIRendererObserving: AnyObject {
    func rendererDidWrite(
        targetID: TargetID,
        declarationIndex: Int,
        phase: SwiftUIRendererWritePhase,
        batchOffset: Duration?
    )
}

/// SwiftUI Renderer가 Target 값을 준비할 수 없는 이유입니다.
enum SwiftUIRendererError: Error, Equatable {
    case missingTrack(TargetID)
    case missingLease(TargetID)
    case releasedTarget(TargetID)
    case unsupportedTargetStore(TargetID)
    case staleLease(TargetID)
}

/// Compiler가 확정한 Motion 경계에서 SwiftUI `MotionValues`를 갱신합니다.
///
/// 중간 Frame 보간은 SwiftUI Animation이 담당합니다. Renderer는 Prime, 후속 Motion의
/// Start, 각 Motion의 End에서만 Target 값을 기록합니다.
@MainActor
final class SwiftUIRenderer: PlaybackRenderer {
    private let observer: (any SwiftUIRendererObserving)?

    init(observer: (any SwiftUIRendererObserving)? = nil) {
        self.observer = observer
    }

    /// 모든 Target의 첫 Motion 시작값을 하나의 비활성 Animation Transaction으로 기록합니다.
    func prime(
        plan: CompiledPlaybackPlan,
        session: PlaybackSession,
        registry: PlaybackSessionRegistry
    ) throws {
        var writes: [(
            store: SwiftUITargetStore,
            values: MotionValues,
            motion: CompiledMotion
        )] = []
        writes.reserveCapacity(plan.targetIDs.count)

        for targetID in plan.targetIDs.sorted(by: Self.sortTargetIDs) {
            guard let track = plan.tracks[targetID] else {
                throw SwiftUIRendererError.missingTrack(targetID)
            }

            let store = try resolveStore(
                targetID: targetID,
                session: session,
                registry: registry
            )
            var values = MotionValues()
            values.applyStartValues(of: track.firstMotion.motion)
            writes.append((store, values, track.firstMotion))
        }

        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            for write in writes {
                write.store.setValues(write.values)
                observer?.rendererDidWrite(
                    targetID: write.motion.targetID,
                    declarationIndex: write.motion.declarationIndex,
                    phase: .prime,
                    batchOffset: nil
                )
            }
        }
    }

    /// 같은 절대 Offset의 Motion을 Task나 `await` 경계 없이 선언 순서대로 시작합니다.
    func render(
        _ batch: PlaybackStartBatch,
        session: PlaybackSession,
        registry: PlaybackSessionRegistry
    ) {
        for compiledMotion in batch.motions {
            guard let lease = session.lease(for: compiledMotion.targetID),
                  registry.canWrite(using: lease),
                  let store = session.bindings.store(for: compiledMotion.targetID)
                    as? SwiftUITargetStore else {
                continue
            }

            let isFirstMotion = session.plan.tracks[compiledMotion.targetID]?
                .firstMotion.declarationIndex == compiledMotion.declarationIndex

            if !isFirstMotion {
                var startValues = store.values
                startValues.applyStartValues(of: compiledMotion.motion)
                applyWithoutAnimation(startValues, to: store)
                observer?.rendererDidWrite(
                    targetID: compiledMotion.targetID,
                    declarationIndex: compiledMotion.declarationIndex,
                    phase: .start,
                    batchOffset: batch.offset
                )
            }

            var endValues = store.values
            endValues.applyEndValues(of: compiledMotion.motion)

            withAnimation(
                compiledMotion.motion.easing.swiftUIAnimation(
                    duration: compiledMotion.duration.timeInterval
                )
            ) {
                store.setValues(endValues)
                observer?.rendererDidWrite(
                    targetID: compiledMotion.targetID,
                    declarationIndex: compiledMotion.declarationIndex,
                    phase: .end,
                    batchOffset: batch.offset
                )
            }
        }
    }

    private func resolveStore(
        targetID: TargetID,
        session: PlaybackSession,
        registry: PlaybackSessionRegistry
    ) throws -> SwiftUITargetStore {
        guard let lease = session.lease(for: targetID) else {
            throw SwiftUIRendererError.missingLease(targetID)
        }

        guard registry.canWrite(using: lease) else {
            throw SwiftUIRendererError.staleLease(targetID)
        }

        guard let store = session.bindings.store(for: targetID) else {
            throw SwiftUIRendererError.releasedTarget(targetID)
        }

        guard let swiftUIStore = store as? SwiftUITargetStore else {
            throw SwiftUIRendererError.unsupportedTargetStore(targetID)
        }

        return swiftUIStore
    }

    private func applyWithoutAnimation(
        _ values: MotionValues,
        to store: SwiftUITargetStore
    ) {
        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            store.setValues(values)
        }
    }

    private static func sortTargetIDs(_ lhs: TargetID, _ rhs: TargetID) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
