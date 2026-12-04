import Foundation
import Testing
@testable import PulseCore

/// Pulse 재생 정책(횟수 · 방향 · 무한 반복)이 시간표와 재생에 반영되는지 확인합니다.
@MainActor
struct PlaybackPolicyTests {
    private let target = TargetID("badge")
    private let grow = Motion(properties: [.scale(from: 1, to: 1.2)], easing: .bezier(.ease), duration: 0.2)
    private let fade = Motion(properties: [.opacity(from: 1, to: 0.5)], easing: .bezier(.out), duration: 0.1)

    private func scheduledMotions(_ pulse: Pulse) throws -> [Motion] {
        try pulse.makeSchedule().motions.map(\.motion)
    }

    @Test("playCount만큼 Motion 목록을 이어서 배치한다")
    func playCountRepeatsMotions() throws {
        let pulse = Pulse(target: target, playCount: 3) { grow; fade }

        let schedule = try pulse.makeSchedule()

        #expect(schedule.motions.map(\.motion) == [grow, fade, grow, fade, grow, fade])
        #expect(schedule.motions.map(\.startTime).enumerated().allSatisfy { index, start in
            abs(start - [0, 0.2, 0.3, 0.5, 0.6, 0.8][index]) < 1e-9
        })
    }

    @Test("reverse는 Motion 순서를 뒤집고 각 Motion을 거꾸로 재생한다")
    func reverseDirection() throws {
        let pulse = Pulse(target: target, direction: .reverse) { grow; fade }

        #expect(try scheduledMotions(pulse) == [fade.reversed, grow.reversed])
    }

    @Test("alternate는 정방향과 역방향을 번갈아 재생한다")
    func alternateDirection() throws {
        let pulse = Pulse(target: target, playCount: 3, direction: .alternate) { grow; fade }

        #expect(try scheduledMotions(pulse) == [grow, fade, fade.reversed, grow.reversed, grow, fade])
    }

    @Test("재생 횟수가 1보다 작으면 시간표를 만들지 않는다")
    func invalidPlayCountThrows() {
        let pulse = Pulse(target: target, playCount: 0) { grow }

        #expect(throws: PulseScheduleError.invalidPlayCount) {
            try pulse.makeSchedule()
        }
    }

    @Test("Timeline 안의 무한 반복 Pulse는 오류다")
    func infiniteInTimelineThrows() {
        let timeline = Timeline {
            Pulse(target: target, playCount: .infinite) { grow }
        }

        #expect(throws: TimelineScheduleError.invalidPulse(target: target, error: .infinitePlayCountInTimeline)) {
            try timeline.makeSchedule()
        }
    }

    @Test("무한 반복 재생은 끝나지 않고 주기마다 처음으로 돌아간다")
    func infiniteLoops() throws {
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(target: target, playCount: .infinite) { grow }))
        let playback = PulsePlayback(plan: plan, required: [target])
        #expect(plan.repeatsForever)
        #expect(plan.duration == .milliseconds(200))

        // 원점 33.4ms, 이후 16.7ms씩 1초 동안 진행합니다.
        var last: Duration?
        for frame in stride(from: 0, through: 1_033_400, by: 16_700) {
            last = playback.frame(target: target, timestamp: .microseconds(frame))
        }

        let time = try #require(last)
        #expect(playback.state == .running)
        #expect(time < .milliseconds(200))
        #expect(playback.progress < 1)
    }

    @Test("alternate 무한 반복은 정방향과 역방향 한 주기를 배치한다")
    func infiniteAlternateCycle() throws {
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(
            target: target,
            playCount: .infinite,
            direction: .alternate
        ) { grow }))

        #expect(plan.tracks[target]?.map(\.motion) == [grow, grow.reversed])
        #expect(plan.duration == .milliseconds(400))
    }

    @Test("정수 리터럴로 재생 횟수를 쓴다")
    func integerLiteral() {
        let count: PlayCount = 2
        #expect(count == .times(2))
    }
}
