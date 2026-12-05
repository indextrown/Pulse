import Foundation
import Testing
@testable import PulseCore

/// 원점 규칙 B가 스파이크 실측 프레임 시퀀스에서 같은 원점을 고르는지 확인합니다.
///
/// 프레임 시각은 탭 이후 마이크로초 정수로 적습니다. Push(42.1 − 17.1)와 조건부 삽입(119.7 − 94.7)은
/// 간격이 정확히 25ms라, 경계 판정이 부동소수 표현에 기대지 않게 하려는 것입니다.
@MainActor
struct OriginRuleTests {
    struct Fixture: Sendable, CustomStringConvertible {
        let name: String
        let frames: [Int]
        let origin: Int

        var description: String { name }
    }

    nonisolated static let fixtures: [Fixture] = [
        Fixture(name: "Push", frames: [17_100, 42_100, 58_800, 75_500, 92_100], origin: 58_800),
        Fixture(name: "Zoom", frames: [59_400, 142_700, 159_400, 192_700, 209_400, 226_000], origin: 226_000),
        Fixture(name: "Sheet", frames: [159_100, 250_700, 259_100, 275_700, 292_400], origin: 275_700),
        Fixture(name: "Tab", frames: [800, 17_500, 50_800, 67_500, 84_100], origin: 84_100),
        Fixture(
            name: "조건부 삽입",
            frames: [11_300, 28_000, 94_700, 119_700, 153_000, 169_700, 186_300],
            origin: 186_300
        ),
        Fixture(name: "대기 상한", frames: [0, 60_000, 120_000, 180_000, 240_000, 300_000], origin: 300_000),
        // 30Hz 간격(33.3ms)은 steadyInterval 25ms를 넘어 안정 프레임이 쌓이지 않고, maxWait 250ms 분기로만 원점이 열립니다.
        Fixture(
            name: "30Hz",
            frames: [0, 33_333, 66_667, 100_000, 133_333, 166_667, 200_000, 233_333, 266_667, 300_000],
            origin: 266_667
        ),
    ]

    @Test("규칙 B는 스파이크 Fixture에서 기록된 원점을 고른다", arguments: fixtures)
    func originMatchesFixture(_ fixture: Fixture) throws {
        let target = TargetID("hero")
        let playback = try makePlayback(targets: [target])

        var origin: Int?
        for frame in fixture.frames {
            if playback.frame(target: target, timestamp: .microseconds(frame)) != nil {
                origin = frame
                break
            }
        }

        #expect(origin == fixture.origin)
        #expect(playback.state == .running)
        #expect(playback.elapsed == .zero)
    }

    @Test("원점 전에는 시간을 돌려주지 않고 첫 Segment의 시작값을 그린다")
    func armedDrawsStartValues() throws {
        let target = TargetID("hero")
        let playback = try makePlayback(targets: [target])

        let values = playback.values(for: target, frame: .microseconds(17_100))

        #expect(playback.state == .armed)
        #expect(playback.isFrameDriving)
        #expect(values == MotionValues(opacity: 0))
    }

    @Test("모든 required Target이 그려지기 전에는 원점을 잡지 않는다")
    func waitsForAllRequiredTargets() throws {
        let title = TargetID("title")
        let card = TargetID("card")
        let playback = try makePlayback(targets: [title, card])

        for frame in stride(from: 0, through: 100_000, by: 16_700) {
            #expect(playback.frame(target: title, timestamp: .microseconds(frame)) == nil)
        }
        #expect(playback.state == .armed)

        // card가 처음 그려진 프레임이 기준이 되고, 그 뒤 안정 프레임 2번에서 원점입니다.
        var origin: Int?
        for frame in stride(from: 116_700, through: 300_000, by: 16_700) {
            _ = playback.frame(target: title, timestamp: .microseconds(frame))
            if playback.frame(target: card, timestamp: .microseconds(frame + 300)) != nil {
                origin = frame
                break
            }
        }
        #expect(origin == 150_100)
    }

    @Test("같은 화면 갱신에서 2ms 안으로 들어온 Target 프레임은 한 프레임으로 묶는다")
    func groupsFramesWithinSameFrameWindow() throws {
        let title = TargetID("title")
        let card = TargetID("card")
        let playback = try makePlayback(targets: [title, card])

        var origin: Int?
        for frame in stride(from: 0, through: 200_000, by: 16_700) {
            let titleTime = playback.frame(target: title, timestamp: .microseconds(frame))
            let cardTime = playback.frame(target: card, timestamp: .microseconds(frame + 1_500))
            if titleTime != nil || cardTime != nil {
                origin = frame
                break
            }
        }

        // 0에서 둘 다 그려지고, 16.7 · 33.4에서 안정 프레임 2번입니다. card의 +1.5ms는 새 프레임이 아닙니다.
        #expect(origin == 33_400)
    }

    @Test("원점 전에 언마운트된 Target은 required에서 빠진다")
    func releasedTargetLeavesRequired() throws {
        let title = TargetID("title")
        let card = TargetID("card")
        let playback = try makePlayback(targets: [title, card])

        _ = playback.frame(target: title, timestamp: .microseconds(0))
        playback.release(card)

        var origin: Int?
        for frame in stride(from: 16_700, through: 200_000, by: 16_700) {
            if playback.frame(target: title, timestamp: .microseconds(frame)) != nil {
                origin = frame
                break
            }
        }

        #expect(origin == 50_100)
        #expect(playback.state == .running)
    }

    @Test("원점 규칙 기본값은 25ms · 2회 · 250ms · 1/30초 · 2ms다")
    func defaultConstants() {
        let rule = OriginRule()

        #expect(rule.steadyInterval == .milliseconds(25))
        #expect(rule.steadyCount == 2)
        #expect(rule.maxWait == .milliseconds(250))
        #expect(rule.maxStep == .seconds(1) / 30)
        #expect(rule.sameFrameWindow == .milliseconds(2))
    }

    private func makePlayback(targets: [TargetID]) throws -> PulsePlayback {
        let pulses = targets.map { target in
            TimelineNode.pulse(Pulse(target: target) {
                Motion(properties: [.opacity(from: 0, to: 1)], easing: .bezier(.out), duration: 0.3)
            })
        }
        let timeline = Timeline { TimelineNode.parallel(pulses) }
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: timeline))
        return PulsePlayback(plan: plan, required: Set(targets))
    }
}
