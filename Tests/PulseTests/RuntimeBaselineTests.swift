import Testing
@testable import Pulse

struct RuntimeBaselineTests {
    @Test("Legacy Runtime은 재생 중인 Target마다 하나의 Task를 만든다")
    @MainActor
    func legacyRuntimeCreatesOneTaskPerTarget() {
        let session = MotionPlaybackSession()
        let targets = (0..<4).map {
            BaselinePlaybackTarget(id: TargetID("target-\($0)"))
        }
        let tracks = targets.map {
            PlaybackTargetTrack(
                motions: [delayedTrackMotion],
                target: $0
            )
        }

        session.play(tracks)

        #expect(session.activeTaskCount == targets.count)
        #expect(session.activePlaybackCount == targets.count)

        for target in targets {
            session.cancel(target: target.id)
        }
    }

    @Test("Legacy Runtime은 모든 숨겨진 Target이 준비될 때까지 Task를 시작하지 않는다")
    @MainActor
    func hiddenTargetsShareOneReadinessDecision() {
        let session = MotionPlaybackSession()
        let targets = (0..<4).map {
            BaselinePlaybackTarget(
                id: TargetID("hidden-\($0)"),
                isReady: false
            )
        }
        let tracks = targets.map {
            PlaybackTargetTrack(
                motions: [delayedTrackMotion],
                target: $0
            )
        }

        session.play(tracks)

        #expect(session.activePlaybackCount == targets.count)
        #expect(session.activeTaskCount == 0)

        for target in targets.dropLast() {
            target.markReady()
        }

        #expect(session.activeTaskCount == 0)

        targets.last?.markReady()

        #expect(session.activeTaskCount == targets.count)

        for target in targets {
            session.cancel(target: target.id)
        }
    }

    @Test("Legacy Runtime은 Replay 100회 뒤 최신 Task와 소유권만 유지한다")
    @MainActor
    func repeatedReplayKeepsOnlyLatestTaskAndOwnership() {
        let session = MotionPlaybackSession()
        let target = BaselinePlaybackTarget(id: TargetID("replay"))
        let track = PlaybackTargetTrack(
            motions: [delayedTrackMotion],
            target: target
        )

        for _ in 0..<100 {
            session.play([track])
        }

        #expect(session.activeTaskCount == 1)
        #expect(session.activePlaybackCount == 1)

        session.cancel(target: target.id)

        #expect(session.activeTaskCount == 0)
        #expect(session.activePlaybackCount == 0)
    }

    @MainActor
    private var delayedTrackMotion: PlaybackTrackMotion {
        PlaybackTrackMotion(
            motion: Motion(
                properties: [.opacity(from: 0, to: 1)],
                easing: .bezier(.ease),
                duration: 0.01,
                delay: 1
            ),
            startTime: 1,
            duration: 0.01
        )
    }
}

@MainActor
private final class BaselinePlaybackTarget: PulsePlaybackTarget {
    let id: TargetID
    private var isReady: Bool
    private var readyAction: (@MainActor () -> Void)?
    private weak var activeSession: (any PulsePlaybackSession)?

    init(id: TargetID, isReady: Bool = true) {
        self.id = id
        self.isReady = isReady
    }

    func activate(_ session: any PulsePlaybackSession) {
        guard activeSession !== session else {
            return
        }

        activeSession?.cancel(target: id)
        activeSession = session
    }

    func performWhenReadyForPlayback(
        _ action: @escaping @MainActor () -> Void
    ) {
        guard !isReady else {
            action()
            return
        }

        readyAction = action
    }

    func markReady() {
        isReady = true
        let action = readyAction
        readyAction = nil
        action?()
    }

    func reset(using motion: Motion) {}

    func applyStartValues(of motion: Motion) {}

    func applyEndValues(of motion: Motion) {}
}
