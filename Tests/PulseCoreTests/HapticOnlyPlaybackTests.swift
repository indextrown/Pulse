import Foundation
import Testing
@testable import PulseCore

/// Motion 없이 Haptic만 담은 재생도 원점에서 Haptic을 부르고 끝나는지 봅니다.
@MainActor
struct HapticOnlyPlaybackTests {
    private let target = TargetID("x")
    private let fade = Motion(properties: [.opacity(from: 0, to: 1)], easing: .bezier(.out), duration: 0.2)

    /// 16.7ms 간격 프레임을 `through`µs까지 `targets`마다 넣고 부른 Haptic을 모읍니다.
    private func run(_ playback: PulsePlayback, targets: [TargetID], through end: Int) -> [(Haptic, Int)] {
        var fired: [(Haptic, Int)] = []
        var now = 0
        playback.onHaptic = { haptic, _ in fired.append((haptic, now)) }
        for frame in stride(from: 0, through: end, by: 16_700) {
            now = frame
            for target in targets {
                _ = playback.frame(target: target, timestamp: .microseconds(frame))
            }
        }
        return fired
    }

    @Test("Haptic만 있는 Pulse는 Target을 갖고, 원점에서 Haptic을 한 번 부른 뒤 finished가 된다")
    func hapticOnlyPulseFiresAtOriginAndFinishes() throws {
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(target: target) { Haptic.success }))
        #expect(plan.targetIDs == [target])

        let playback = PulsePlayback(plan: plan, required: [target])
        let fired = run(playback, targets: [target], through: 200_000)

        #expect(fired.map(\.0) == [.success])
        #expect(playback.state == .finished)
    }

    @Test("무한 반복을 걸어도 반복할 길이가 없으면 한 번 울리고 끝난다")
    func infiniteHapticOnlyPulseFiresOnceAndFinishes() throws {
        let pulse = Pulse(target: target, playCount: .infinite) { Haptic.selection }
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: pulse))

        let playback = PulsePlayback(plan: plan, required: [target])
        let fired = run(playback, targets: [target], through: 300_000)

        #expect(fired.map(\.0) == [.selection])
        #expect(playback.state == .finished)
    }

    @Test("Timeline serial 두 번째의 Haptic만 있는 Pulse는 앞 Pulse가 끝나는 시각에 울린다")
    func hapticOnlyPulseInSerialFiresWhenPreviousEnds() throws {
        let card = TargetID("card")
        let timeline = Timeline {
            serial {
                Pulse(target: card) { fade }
                Pulse(target: target) { Haptic.success }
            }
        }
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: timeline))
        #expect(plan.targetIDs == [card, target])

        let playback = PulsePlayback(plan: plan, required: [card, target])
        let fired = run(playback, targets: [card, target], through: 400_000)

        // 원점은 33.4ms 프레임이고, 그 뒤 0.2초가 지나는 첫 프레임(233.8ms)에서 울립니다.
        #expect(fired.map(\.0) == [.success])
        #expect(fired.first.map { $0.1 } == 233_800)
        #expect(playback.state == .finished)
    }
}
