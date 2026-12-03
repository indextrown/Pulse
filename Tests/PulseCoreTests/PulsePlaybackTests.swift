import Foundation
import Testing
@testable import PulseCore

/// 원점 이후 시간 진행과 pause · resume · seek · cancel · 종료를 가짜 프레임 시각으로 확인합니다.
@MainActor
struct PulsePlaybackTests {
    private let target = TargetID("hero")

    /// 0.3초 Bezier 하나. 16.7ms 간격 프레임에서 0 · 16.7 · 33.4에 원점(33.4ms)이 잡힙니다.
    private func makePlayback(easing: Easing = .bezier(.out), duration: TimeInterval? = 0.3) throws -> PulsePlayback {
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(target: target) {
            Motion(properties: [.opacity(from: 0, to: 1)], easing: easing, duration: duration)
        }))
        return PulsePlayback(plan: plan, required: [target])
    }

    /// 원점까지 프레임을 넣고 원점 시각(µs)을 돌려줍니다.
    private func reachOrigin(_ playback: PulsePlayback) -> Int {
        for frame in stride(from: 0, through: 33_400, by: 16_700) {
            _ = playback.frame(target: target, timestamp: .microseconds(frame))
        }
        return 33_400
    }

    @Test("원점 뒤에는 프레임 간격만큼 시간이 흐른다")
    func runningAccumulatesFrameIntervals() throws {
        let playback = try makePlayback()
        let origin = reachOrigin(playback)

        let time = playback.frame(target: target, timestamp: .microseconds(origin + 16_700))

        #expect(time == .microseconds(16_700))
        #expect(playback.state == .running)
    }

    @Test("프레임이 끊기면 한 프레임에 최대 1/30초만 진행한다")
    func frameGapIsCappedAtMaxStep() throws {
        let playback = try makePlayback()
        let origin = reachOrigin(playback)

        let time = playback.frame(target: target, timestamp: .microseconds(origin + 200_000))

        #expect(time == OriginRule().maxStep)
    }

    @Test("pause 동안의 시간은 elapsed에 더하지 않고, resume 뒤 첫 프레임은 0만큼 진행한다")
    func pauseDoesNotAccumulateTime() throws {
        let playback = try makePlayback()
        let origin = reachOrigin(playback)
        _ = playback.frame(target: target, timestamp: .microseconds(origin + 16_700))

        playback.pause()
        #expect(playback.state == .paused)
        #expect(!playback.isFrameDriving)

        playback.resume()
        #expect(playback.state == .running)
        let afterResume = playback.frame(target: target, timestamp: .microseconds(origin + 5_000_000))
        let next = playback.frame(target: target, timestamp: .microseconds(origin + 5_016_700))

        #expect(afterResume == .microseconds(16_700))
        #expect(next == .microseconds(33_400))
    }

    @Test("원점 전 seek는 보관했다가 원점에서 적용한다")
    func seekBeforeOriginAppliesAtOrigin() throws {
        let playback = try makePlayback()
        playback.seek(to: 0.5)

        #expect(playback.state == .armed)
        #expect(playback.progress == 0.5)

        let origin = reachOrigin(playback)
        #expect(playback.elapsed == .milliseconds(150))
        #expect(playback.frame(target: target, timestamp: .microseconds(origin + 16_700)) == .microseconds(166_700))
    }

    @Test("원점 뒤 seek는 elapsed를 바로 바꾼다")
    func seekWhileRunningMovesElapsed() throws {
        let playback = try makePlayback()
        _ = reachOrigin(playback)

        playback.seek(to: 0.25)

        #expect(playback.elapsed == .milliseconds(75))
        #expect(playback.progress == 0.25)
    }

    @Test("elapsed가 settleDuration에 닿으면 finished가 되고 끝값을 그린다")
    func finishesAtSettleDuration() throws {
        let playback = try makePlayback()
        var states: [PulsePlayback.State] = []
        playback.onStateChange = { states.append($0) }
        let origin = reachOrigin(playback)

        var frame = origin
        while playback.state == .running {
            frame += 16_700
            _ = playback.frame(target: target, timestamp: .microseconds(frame))
        }

        #expect(playback.state == .finished)
        #expect(!playback.isFrameDriving)
        #expect(playback.elapsed == playback.plan.settleDuration)
        #expect(playback.progress == 1)
        #expect(playback.values(for: target, frame: .microseconds(frame + 16_700)) == MotionValues(opacity: 1))
        #expect(states == [.running, .finished])
    }

    @Test("Spring 잔여 진동 구간에서도 progress는 1을 넘지 않는다")
    func progressIsClampedDuringSpringResidual() throws {
        let playback = try makePlayback(easing: .spring(.large), duration: nil)
        _ = reachOrigin(playback)

        playback.seek(to: 1)

        #expect(playback.progress == 1)
        #expect(playback.state == .running)
        #expect(playback.elapsed < playback.plan.settleDuration)
    }

    @Test("cancel 뒤에는 시간이 흐르지 않고 마지막 값을 그린다")
    func cancelKeepsLastValues() throws {
        let playback = try makePlayback()
        let origin = reachOrigin(playback)
        let last = playback.values(for: target, frame: .microseconds(origin + 100_000))

        playback.cancel()

        #expect(playback.state == .cancelled)
        #expect(!playback.isFrameDriving)
        #expect(playback.values(for: target, frame: .microseconds(origin + 300_000)) == last)
    }

    @Test("모든 Target을 놓으면 cancelled가 된다")
    func releasingAllTargetsCancels() throws {
        let playback = try makePlayback()
        _ = reachOrigin(playback)

        playback.release(target)

        #expect(playback.state == .cancelled)
        #expect(playback.targets.isEmpty)
    }

    @Test("끝난 재생은 pause · resume · cancel로 상태가 바뀌지 않는다")
    func finishedIgnoresControls() throws {
        let playback = try makePlayback()
        let origin = reachOrigin(playback)
        _ = playback.frame(target: target, timestamp: .microseconds(origin + 16_700))
        playback.seek(to: 1)
        _ = playback.frame(target: target, timestamp: .microseconds(origin + 33_400))
        #expect(playback.state == .finished)

        playback.pause()
        playback.resume()
        playback.cancel()

        #expect(playback.state == .finished)
    }
}
