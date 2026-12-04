import Foundation
import Testing
@testable import PulseCore

/// Haptic을 Builder에 선언한 자리에 배치하고, 재생 시각이 그 자리를 지날 때 한 번씩 부르는지 확인합니다.
@MainActor
struct HapticTests {
    private let target = TargetID("like")
    private let up = Motion(properties: [.scale(from: 1, to: 1.2)], easing: .bezier(.out), duration: 0.1)
    private let down = Motion(properties: [.scale(from: 1.2, to: 1)], easing: .bezier(.out), duration: 0.1)

    private func plan(_ pulse: Pulse) throws -> MotionPlan {
        try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: pulse))
    }

    /// 16.7ms 간격 프레임을 `through`µs까지 넣고 부른 Haptic을 모읍니다. 원점은 33.4ms입니다.
    private func run(_ playback: PulsePlayback, through end: Int) -> [Haptic] {
        var fired: [Haptic] = []
        playback.onHaptic = { haptic, _ in fired.append(haptic) }
        for frame in stride(from: 0, through: end, by: 16_700) {
            _ = playback.frame(target: target, timestamp: .microseconds(frame))
        }
        return fired
    }

    @Test("Builder는 Haptic 앞에 선언한 Motion 수를 자리로 기록한다")
    func builderRecordsPositions() {
        let pulse = Pulse(target: target) {
            Haptic.selection
            up
            Haptic.impact(.light)
            down
            Haptic.success
        }

        #expect(pulse.motions == [up, down])
        #expect(pulse.haptics == [
            PulseHaptic(.selection, afterMotionCount: 0),
            PulseHaptic(.impact(.light), afterMotionCount: 1),
            PulseHaptic(.success, afterMotionCount: 2)
        ])
    }

    @Test("Motion 배열만 받는 Builder는 Haptic을 뺀다")
    func motionOnlyBuilderDropsHaptics() {
        @MotionBuilder func build() -> [Motion] {
            up
            Haptic.selection
            down
        }

        #expect(build() == [up, down])
    }

    @Test("Haptic은 앞 Motion이 끝나는 시각에 배치된다")
    func eventsArePlacedAtCursor() throws {
        let plan = try plan(Pulse(target: target) {
            Haptic.selection
            up
            Haptic.impact(.light)
            down
            Haptic.success
        })

        #expect(plan.hapticEvents.map(\.time) == [.zero, .milliseconds(100), .milliseconds(200)])
        #expect(plan.hapticEvents.map(\.haptic) == [.selection, .impact(.light), .success])
    }

    @Test("재생은 시각이 자리를 지날 때 Haptic을 한 번씩 부른다")
    func playbackFiresOnce() throws {
        let playback = PulsePlayback(plan: try plan(Pulse(target: target) {
            Haptic.selection
            up
            Haptic.impact(.light)
            down
            Haptic.success
        }), required: [target])

        let originOnly = run(playback, through: 33_400)
        #expect(originOnly == [.selection])

        let rest = run(playback, through: 400_000)
        #expect(rest == [.impact(.light), .success])
        #expect(playback.state == .finished)
    }

    @Test("reverse는 Haptic 자리도 거꾸로 배치한다")
    func reverseMirrorsHaptics() throws {
        let plan = try plan(Pulse(target: target, direction: .reverse) {
            Haptic.selection
            up
            down
        })

        #expect(plan.hapticEvents.map(\.time) == [.milliseconds(200)])
    }

    @Test("Timeline 안의 Haptic은 Pulse의 시작 시각만큼 늦게 배치된다")
    func timelineOffsetsHaptics() throws {
        let other = TargetID("badge")
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: Timeline {
            serial {
                Pulse(target: target) { Haptic.selection; up }
                Pulse(target: other) { Haptic.success; down }
            }
        }))

        #expect(plan.hapticEvents.map(\.time) == [.zero, .milliseconds(100)])
        #expect(plan.hapticEvents.map(\.target) == [target, other])
    }

    @Test("무한 반복은 주기마다 Haptic을 다시 부른다")
    func infiniteRefires() throws {
        let playback = PulsePlayback(plan: try plan(Pulse(target: target, playCount: .infinite) {
            Haptic.selection
            up
        }), required: [target])

        // 원점 33.4ms 뒤 약 0.5초 동안 0.1초 주기를 다섯 번 지납니다.
        let fired = run(playback, through: 533_400)

        #expect(fired.count >= 5)
        #expect(fired.allSatisfy { $0 == .selection })
    }

    @Test("seek으로 건너뛴 Haptic은 부르지 않는다")
    func seekSkipsHaptics() throws {
        let playback = PulsePlayback(plan: try plan(Pulse(target: target) {
            up
            Haptic.impact(.light)
            down
        }), required: [target])
        _ = run(playback, through: 33_400)

        playback.seek(to: 0.9)
        var fired: [Haptic] = []
        playback.onHaptic = { haptic, _ in fired.append(haptic) }
        _ = playback.frame(target: target, timestamp: .microseconds(50_100))

        #expect(fired.isEmpty)
    }
}
