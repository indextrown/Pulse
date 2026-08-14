import Testing
@testable import Pulse

struct TimelinePlaybackTests {
    @Test("Timeline은 여러 Target의 Motion을 같은 시간표에서 재생한다")
    @MainActor
    func timelinePlaysMultipleTargets() async throws {
        let firstTarget = PulseTarget()
        let secondTarget = PulseTarget()
        let timeline = Timeline {
            parallel {
                Pulse(target: firstTarget) {
                    motion(from: 0.1, to: 0.7, duration: 0.01, delay: 0.01)
                }
                Pulse(target: secondTarget) {
                    motion(from: 0.2, to: 0.8, duration: 0.01, delay: 0.01)
                }
            }
        }

        timeline.play()

        #expect(firstTarget.values.opacity == 0.1)
        #expect(secondTarget.values.opacity == 0.2)
        #expect(firstTarget.isPlaying)
        #expect(secondTarget.isPlaying)

        try await waitUntilPlaybackFinishes([firstTarget, secondTarget])

        #expect(firstTarget.values.opacity == 0.7)
        #expect(secondTarget.values.opacity == 0.8)
        #expect(!firstTarget.isPlaying)
        #expect(!secondTarget.isPlaying)
    }

    @Test("Legacy Timeline은 모든 숨겨진 Target의 준비 신호 뒤 함께 재생한다")
    @MainActor
    func timelineWaitsForEveryHiddenTarget() async throws {
        let firstTarget = PulseTarget(.hidden)
        let secondTarget = PulseTarget(.hidden)
        let timeline = Timeline {
            parallel {
                Pulse(target: firstTarget) {
                    motion(from: 0, to: 0.7, duration: 0.01)
                }
                Pulse(target: secondTarget) {
                    motion(from: 0, to: 0.8, duration: 0.01)
                }
            }
        }

        PlaybackRuntimeSelector.withMode(.legacy) {
            timeline.play()
        }
        firstTarget.resolvedStorage.markReadyForPlayback()
        try await Task.sleep(for: .milliseconds(20))

        #expect(firstTarget.values.opacity == 0)
        #expect(secondTarget.values.opacity == 0)
        #expect(firstTarget.isPlaying)
        #expect(secondTarget.isPlaying)

        secondTarget.resolvedStorage.markReadyForPlayback()
        try await waitUntilPlaybackFinishes([firstTarget, secondTarget])

        #expect(firstTarget.values.opacity == 0.7)
        #expect(secondTarget.values.opacity == 0.8)
        #expect(!firstTarget.isPlaying)
        #expect(!secondTarget.isPlaying)
    }

    @Test("Timeline을 다시 재생하면 이전에 예약한 Motion을 실행하지 않는다")
    @MainActor
    func replayCancelsPreviouslyScheduledMotion() async throws {
        let target = PulseTarget()
        let previousTimeline = Timeline {
            Pulse(target: target) {
                motion(from: 0.1, to: 0.9, duration: 0.01, delay: 0.2)
            }
        }
        let latestTimeline = Timeline {
            Pulse(target: target) {
                motion(from: 0.2, to: 0.6, duration: 0.01)
            }
        }

        previousTimeline.play()
        try await Task.sleep(for: .milliseconds(20))
        latestTimeline.play()
        try await waitUntilPlaybackFinishes([target])
        try await Task.sleep(for: .milliseconds(230))

        #expect(target.values.opacity == 0.6)
        #expect(!target.isPlaying)
    }

    @Test("PulseTarget을 취소하면 Timeline의 이후 Motion을 실행하지 않는다")
    @MainActor
    func targetCancellationStopsRemainingTimelineMotions() async throws {
        let target = PulseTarget()
        let timeline = Timeline {
            Pulse(target: target) {
                motion(from: 0.1, to: 0.8, duration: 0.01)
                motion(from: 0.8, to: 0.2, duration: 0.01, delay: 0.2)
            }
        }

        timeline.play()
        try await waitUntilOpacityBecomes(0.8, on: target)
        target.cancel()
        try await Task.sleep(for: .milliseconds(230))

        #expect(target.values.opacity == 0.8)
        #expect(!target.isPlaying)
    }

    @Test("같은 Target의 겹치지 않는 Pulse를 하나의 Timeline 트랙으로 재생한다")
    @MainActor
    func nonOverlappingPulsesShareOneTargetTrack() async throws {
        let target = PulseTarget()
        let timeline = Timeline {
            parallel {
                Pulse(target: target) {
                    motion(from: 0.1, to: 0.4, duration: 0.01)
                }
                Pulse(target: target) {
                    motion(from: 0.4, to: 0.9, duration: 0.01, delay: 0.03)
                }
            }
        }

        timeline.play()
        try await waitUntilPlaybackFinishes([target])

        #expect(target.values.opacity == 0.9)
        #expect(!target.isPlaying)
    }

    @Test("Timeline 재생 계획은 TargetID만 가진 Pulse를 거절한다")
    @MainActor
    func playbackPlanRejectsUnboundTarget() {
        let targetID = TargetID("hero-card")
        let timeline = Timeline {
            Pulse(target: targetID) {
                motion(from: 0, to: 1, duration: 0.1)
            }
        }

        #expect(throws: TimelinePlaybackError.unboundTarget(targetID)) {
            try TimelinePlaybackPlan(timeline: timeline)
        }
    }

    @Test("Timeline 재생 계획은 생명주기가 끝난 Target을 거절한다")
    @MainActor
    func playbackPlanRejectsReleasedTarget() {
        var target: PulseTarget? = PulseTarget(id: "hero-card")
        let timeline = Timeline {
            Pulse(target: target!) {
                motion(from: 0, to: 1, duration: 0.1)
            }
        }
        target = nil

        #expect(throws: TimelinePlaybackError.releasedTarget(
            TargetID("hero-card")
        )) {
            try TimelinePlaybackPlan(timeline: timeline)
        }
    }

    @Test("Timeline 재생 계획은 같은 ID에 연결된 서로 다른 Target을 거절한다")
    @MainActor
    func playbackPlanRejectsAmbiguousTarget() {
        let firstTarget = PulseTarget(id: "hero-card")
        let secondTarget = PulseTarget(id: "hero-card")
        let timeline = Timeline {
            serial {
                Pulse(target: firstTarget) {
                    motion(from: 0, to: 0.5, duration: 0.1)
                }
                Pulse(target: secondTarget) {
                    motion(from: 0.5, to: 1, duration: 0.1)
                }
            }
        }

        #expect(throws: TimelinePlaybackError.ambiguousTarget(
            TargetID("hero-card")
        )) {
            try TimelinePlaybackPlan(timeline: timeline)
        }
    }

    private func motion(
        from: Double,
        to: Double,
        duration: Double,
        delay: Double = 0
    ) -> Motion {
        Motion(
            properties: [.opacity(from: from, to: to)],
            easing: .bezier(.ease),
            duration: duration,
            delay: delay
        )
    }

    @MainActor
    private func waitUntilPlaybackFinishes(
        _ targets: [PulseTarget]
    ) async throws {
        for _ in 0..<100 {
            guard targets.contains(where: \.isPlaying) else {
                return
            }

            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @MainActor
    private func waitUntilOpacityBecomes(
        _ expectedOpacity: Double,
        on target: PulseTarget
    ) async throws {
        for _ in 0..<100 {
            guard target.values.opacity != expectedOpacity else {
                return
            }

            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
