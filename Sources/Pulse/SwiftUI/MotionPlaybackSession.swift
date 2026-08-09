import SwiftUI

struct PlaybackTrackMotion {
    let motion: Motion
    let startTime: TimeInterval
    let duration: TimeInterval

    var endTime: TimeInterval {
        startTime + duration
    }
}

@MainActor
final class MotionPlaybackSession: PulsePlaybackSession {
    private var playbackTasks: [TargetID: Task<Void, Never>] = [:]
    private var playbackIDs: [TargetID: UUID] = [:]

    func play(
        _ motions: [PlaybackTrackMotion],
        on target: any PulsePlaybackTarget
    ) {
        guard let firstMotion = motions.first else {
            return
        }

        target.activate(self)
        cancel(target: target.id)
        target.reset(using: firstMotion.motion)

        let playbackID = UUID()
        let targetID = target.id
        let targetReference = PulsePlaybackTargetReference(target: target)

        playbackIDs[targetID] = playbackID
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
        playbackTasks[target] != nil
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
