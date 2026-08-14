import SwiftUI

enum TimelinePlaybackError: Error, Equatable {
    case invalidSchedule(TimelineScheduleError)
    case unboundTarget(TargetID)
    case releasedTarget(TargetID)
    case ambiguousTarget(TargetID)
}

@MainActor
struct TimelinePlaybackPlan {
    let compiledPlan: CompiledPlaybackPlan
    let targets: [TargetID: any PulsePlaybackTarget]

    init(timeline: Timeline) throws {
        do {
            compiledPlan = try timeline.makeCompiledPlaybackPlan()
        } catch let error as TimelineScheduleError {
            throw TimelinePlaybackError.invalidSchedule(error)
        }

        var targets: [TargetID: any PulsePlaybackTarget] = [:]

        for pulse in timeline.pulses {
            guard pulse.hasPlaybackTarget else {
                throw TimelinePlaybackError.unboundTarget(pulse.target)
            }

            guard let target = pulse.resolvedPlaybackTarget else {
                throw TimelinePlaybackError.releasedTarget(pulse.target)
            }

            if let existingTarget = targets[pulse.target],
               ObjectIdentifier(existingTarget) != ObjectIdentifier(target) {
                throw TimelinePlaybackError.ambiguousTarget(pulse.target)
            }

            targets[pulse.target] = target
        }

        self.targets = targets
    }
}

public extension Timeline {
    /// 연결된 SwiftUI Target에서 Timeline을 재생합니다.
    ///
    /// Timeline에 포함된 모든 Pulse는 `PulseTarget`으로 만들어야 합니다. 유효하지 않은
    /// 시간표나 Target 연결은 디버그 환경에서 개발 오류로 보고하고 재생하지 않습니다.
    /// 모든 Target의 최초 표시가 준비되면 하나의 공통 시점에서 재생합니다. Target의
    /// 생명주기가 끝났다면 아무 동작도 하지 않습니다.
    @MainActor
    func play() {
        do {
            try PlaybackRuntimeSelector.run(
                legacy: {
                    try playUsingLegacyRuntime()
                },
                runtimeV2: {
                    try playUsingRuntimeV2()
                }
            )
        } catch TimelinePlaybackError.releasedTarget {
            return
        } catch {
            assertionFailure("Timeline.play() failed: \(error)")
        }
    }
}

private extension Timeline {
    @MainActor
    func playUsingRuntimeV2() throws {
        do {
            _ = try PlaybackRuntime.shared.play(
                definition: PlaybackDefinitionSnapshot(timeline: self),
                bindings: TargetBindingSnapshot(timeline: self)
            )
        } catch PlaybackRuntimeError.compilation(let error) {
            throw TimelinePlaybackError.invalidSchedule(
                error.timelineScheduleError
            )
        } catch PlaybackRuntimeError.binding(let error) {
            throw error.timelinePlaybackError
        }
    }

    @MainActor
    func playUsingLegacyRuntime() throws {
        let plan = try TimelinePlaybackPlan(timeline: self)
        let session = MotionPlaybackSession()
        var tracks: [PlaybackTargetTrack] = []
        tracks.reserveCapacity(plan.compiledPlan.tracks.count)

        for (targetID, compiledTrack) in plan.compiledPlan.tracks {
            guard let target = plan.targets[targetID] else {
                assertionFailure(
                    "Timeline.play() could not resolve target: \(targetID.rawValue)"
                )
                return
            }

            let motions = compiledTrack.motions.map {
                PlaybackTrackMotion(
                    motion: $0.motion,
                    startTime: $0.startOffset.timeInterval,
                    duration: $0.duration.timeInterval
                )
            }
            tracks.append(
                PlaybackTargetTrack(
                    motions: motions,
                    target: target
                )
            )
        }

        session.play(tracks)
    }

    var pulses: [Pulse] {
        nodes.flatMap(\.pulses)
    }
}

private extension TargetBindingResolutionError {
    var timelinePlaybackError: TimelinePlaybackError {
        switch self {
        case .missingBinding(let targetID):
            .unboundTarget(targetID)
        case .releasedTarget(let targetID):
            .releasedTarget(targetID)
        case .targetIDMismatch(let targetID, _),
             .ambiguousBinding(let targetID):
            .ambiguousTarget(targetID)
        }
    }
}

private extension TimelineNode {
    var pulses: [Pulse] {
        switch self {
        case .pulse(let pulse):
            [pulse]
        case .serial(let nodes),
             .parallel(let nodes),
             .stagger(_, let nodes):
            nodes.flatMap(\.pulses)
        }
    }
}
