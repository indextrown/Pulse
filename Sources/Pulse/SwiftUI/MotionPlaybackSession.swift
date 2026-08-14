import SwiftUI

struct PlaybackTrackMotion {
    let motion: Motion
    let startTime: TimeInterval
    let duration: TimeInterval

    var endTime: TimeInterval {
        startTime + duration
    }
}

/// 하나의 공통 재생 시점을 공유할 Target 트랙입니다.
@MainActor
struct PlaybackTargetTrack {
    let motions: [PlaybackTrackMotion]
    let target: any PulsePlaybackTarget
}

@MainActor
final class MotionPlaybackSession: PulsePlaybackSession {
    private var playbackTasks: [TargetID: Task<Void, Never>] = [:]
    private var playbackIDs: [TargetID: UUID] = [:]

    /// Baseline 테스트가 현재 Legacy Runtime의 Target별 Task 구조를 기록할 때 사용합니다.
    var activeTaskCount: Int {
        playbackTasks.count
    }

    /// Baseline 테스트가 Replay 뒤 남은 재생 소유권 수를 확인할 때 사용합니다.
    var activePlaybackCount: Int {
        playbackIDs.count
    }

    func play(
        _ motions: [PlaybackTrackMotion],
        on target: any PulsePlaybackTarget
    ) {
        play([
            PlaybackTargetTrack(
                motions: motions,
                target: target
            )
        ])
    }

    func play(_ tracks: [PlaybackTargetTrack]) {
        let preparedTracks = tracks.compactMap(prepare)

        guard !preparedTracks.isEmpty else {
            return
        }

        let readinessBarrier = PlaybackReadinessBarrier(
            requiredTargetIDs: Set(preparedTracks.map(\.targetID))
        ) { [self] in
            for track in preparedTracks {
                guard isCurrent(track.playbackID, for: track.targetID),
                      let target = track.targetReference.target else {
                    continue
                }

                start(
                    track.motions,
                    on: target,
                    targetID: track.targetID,
                    playbackID: track.playbackID,
                    firstMotion: track.firstMotion,
                    targetReference: track.targetReference
                )
            }
        }

        for track in preparedTracks {
            guard let target = track.targetReference.target else {
                continue
            }

            target.performWhenReadyForPlayback { [self, readinessBarrier] in
                guard isCurrent(track.playbackID, for: track.targetID) else {
                    return
                }

                readinessBarrier.markReady(target: track.targetID)
            }
        }
    }

    private func prepare(
        _ track: PlaybackTargetTrack
    ) -> PreparedPlaybackTrack? {
        guard let firstMotion = track.motions.first else {
            return nil
        }

        let target = track.target
        target.activate(self)
        cancel(target: target.id)

        let playbackID = UUID()
        let targetID = target.id
        let targetReference = PulsePlaybackTargetReference(target: target)

        playbackIDs[targetID] = playbackID

        return PreparedPlaybackTrack(
            motions: track.motions,
            targetID: targetID,
            playbackID: playbackID,
            firstMotion: firstMotion.motion,
            targetReference: targetReference
        )
    }

    private func start(
        _ motions: [PlaybackTrackMotion],
        on target: any PulsePlaybackTarget,
        targetID: TargetID,
        playbackID: UUID,
        firstMotion: Motion,
        targetReference: PulsePlaybackTargetReference
    ) {
        target.reset(using: firstMotion)
        playbackTasks[targetID] = Task { @MainActor [self, targetReference] in
            await run(
                motions,
                on: targetReference,
                targetID: targetID,
                playbackID: playbackID
            )
        }
    }

    func cancel(target: TargetID) {
        playbackTasks.removeValue(forKey: target)?.cancel()
        playbackIDs.removeValue(forKey: target)
    }

    func isPlaying(target: TargetID) -> Bool {
        playbackIDs[target] != nil
    }

    private func run(
        _ motions: [PlaybackTrackMotion],
        on targetReference: PulsePlaybackTargetReference,
        targetID: TargetID,
        playbackID: UUID
    ) async {
        defer { finish(playbackID, for: targetID) }

        var previousEndTime: TimeInterval = 0

        for (index, resolvedMotion) in motions.enumerated() {
            let waitTime = resolvedMotion.startTime - previousEndTime

            guard await wait(for: waitTime),
                  isCurrent(playbackID, for: targetID),
                  let target = targetReference.target else {
                return
            }

            if index > 0 {
                target.applyStartValues(of: resolvedMotion.motion)
            }

            withAnimation(resolvedMotion.motion.swiftUIAnimation) {
                target.applyEndValues(of: resolvedMotion.motion)
            }

            guard await wait(for: resolvedMotion.duration),
                  isCurrent(playbackID, for: targetID) else {
                return
            }

            previousEndTime = resolvedMotion.endTime
        }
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

@MainActor
private struct PreparedPlaybackTrack {
    let motions: [PlaybackTrackMotion]
    let targetID: TargetID
    let playbackID: UUID
    let firstMotion: Motion
    let targetReference: PulsePlaybackTargetReference
}

@MainActor
private final class PlaybackReadinessBarrier {
    private let requiredTargetIDs: Set<TargetID>
    private var readyTargetIDs: Set<TargetID> = []
    private var action: (@MainActor () -> Void)?

    init(
        requiredTargetIDs: Set<TargetID>,
        action: @escaping @MainActor () -> Void
    ) {
        self.requiredTargetIDs = requiredTargetIDs
        self.action = action
    }

    func markReady(target: TargetID) {
        readyTargetIDs.insert(target)

        guard readyTargetIDs == requiredTargetIDs else {
            return
        }

        let action = action
        self.action = nil
        action?()
    }
}
