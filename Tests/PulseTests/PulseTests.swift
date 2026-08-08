import Testing
@testable import Pulse

struct PulseTests {
    @Test("Pulse는 대상과 선언한 Motion 순서를 보존한다")
    func pulsePreservesTargetAndMotionOrder() {
        let appear = Motion(
            properties: [
                .opacity(from: 0, to: 1),
                .translateY(from: 16, to: 0)
            ],
            easing: .bezier(.ease),
            duration: 0.25
        )
        let settle = Motion(
            properties: [.scale(from: 1.05, to: 1)],
            easing: .spring(.basic)
        )
        let target = TargetID("hero-card")

        let pulse = Pulse(target: target, motions: [appear, settle])

        #expect(pulse.target == target)
        #expect(pulse.motions == [appear, settle])
        #expect(pulse.motions != [settle, appear])
    }

    @Test("Pulse는 Motion 순서와 Delay를 반영해 시간표를 만든다")
    func pulseResolvesSequentialMotionSchedule() throws {
        let appear = Motion(
            properties: [.opacity(from: 0, to: 1)],
            easing: .bezier(.ease),
            duration: 0.25,
            delay: 0.1
        )
        let settle = Motion(
            properties: [.scale(from: 1.05, to: 1)],
            easing: .spring(.basic),
            delay: 0.05
        )
        let pulse = Pulse(
            target: TargetID("hero-card"),
            motions: [appear, settle]
        )

        let schedule = try pulse.makeSchedule()

        #expect(schedule.target == TargetID("hero-card"))
        #expect(schedule.motions.count == 2)
        #expect(schedule.motions[0].motion == appear)
        #expect(schedule.motions[0].startTime == 0.1)
        #expect(schedule.motions[0].duration == 0.25)
        #expect(schedule.motions[0].endTime == 0.35)
        #expect(schedule.motions[1].motion == settle)
        #expect(abs(schedule.motions[1].startTime - 0.4) < 0.000_001)
        #expect(schedule.motions[1].duration == Easing.Spring.basic.defaultDuration)
        #expect(abs(schedule.motions[1].endTime - 0.9) < 0.000_001)
        #expect(abs(schedule.totalDuration - 0.9) < 0.000_001)
    }

    @Test("Pulse는 실행할 수 없는 Motion 설명을 거절한다")
    func pulseRejectsInvalidMotionDescriptions() {
        let emptyProperties = Pulse(
            target: TargetID("hero-card"),
            motions: [
                Motion(properties: [], easing: .spring(.basic))
            ]
        )
        let negativeDelay = Pulse(
            target: TargetID("hero-card"),
            motions: [
                Motion(
                    properties: [.opacity(from: 0, to: 1)],
                    easing: .spring(.basic),
                    delay: -0.1
                )
            ]
        )
        let zeroDuration = Pulse(
            target: TargetID("hero-card"),
            motions: [
                Motion(
                    properties: [.opacity(from: 0, to: 1)],
                    easing: .spring(.basic),
                    duration: 0
                )
            ]
        )
        let duplicateProperty = Pulse(
            target: TargetID("hero-card"),
            motions: [
                Motion(
                    properties: [
                        .opacity(from: 0, to: 1),
                        .opacity(from: 1, to: 0)
                    ],
                    easing: .spring(.basic)
                )
            ]
        )
        let nonFinitePropertyValue = Pulse(
            target: TargetID("hero-card"),
            motions: [
                Motion(
                    properties: [
                        .translateX(from: .nan, to: 0)
                    ],
                    easing: .spring(.basic)
                )
            ]
        )

        #expect(
            scheduleError(for: emptyProperties) == .emptyProperties(motionIndex: 0)
        )
        #expect(
            scheduleError(for: negativeDelay) == .invalidDelay(motionIndex: 0)
        )
        #expect(
            scheduleError(for: zeroDuration) == .invalidDuration(motionIndex: 0)
        )
        #expect(
            scheduleError(for: duplicateProperty) == .duplicateProperty(
                motionIndex: 0,
                property: .opacity
            )
        )
        #expect(
            scheduleError(for: nonFinitePropertyValue) == .invalidPropertyValue(
                motionIndex: 0,
                property: .translateX
            )
        )
    }

    @Test("PulsePlayer는 같은 Target의 이전 재생을 취소하고 새 재생만 유지한다")
    @MainActor
    func playerKeepsOnlyLatestPlaybackForTarget() async throws {
        let target = PulseTarget(id: TargetID("hero-card"))
        let player = PulsePlayer()
        let firstPulse = Pulse(
            target: target.id,
            motions: [
                Motion(
                    properties: [.opacity(from: 0, to: 1)],
                    easing: .bezier(.ease),
                    duration: 0.1,
                    delay: 0.1
                )
            ]
        )
        let latestPulse = Pulse(
            target: target.id,
            motions: [
                Motion(
                    properties: [.opacity(from: 0.2, to: 0.8)],
                    easing: .bezier(.ease),
                    duration: 0.1,
                    delay: 0.3
                )
            ]
        )

        try player.play(firstPulse, on: target)
        try await Task.sleep(for: .milliseconds(30))
        try player.play(latestPulse, on: target)

        #expect(target.values.opacity == 0.2)
        #expect(player.isPlaying(target: target.id))

        try await Task.sleep(for: .milliseconds(180))

        #expect(target.values.opacity == 0.2)

        try await Task.sleep(for: .milliseconds(250))

        #expect(target.values.opacity == 0.8)
        #expect(!player.isPlaying(target: target.id))
    }

    @Test("PulsePlayer는 취소 뒤 아직 적용하지 않은 Motion을 실행하지 않는다")
    @MainActor
    func playerStopsPendingMotionWhenCancelled() async throws {
        let target = PulseTarget(id: TargetID("hero-card"))
        let player = PulsePlayer()
        let pulse = Pulse(
            target: target.id,
            motions: [
                Motion(
                    properties: [.scale(from: 0.8, to: 1)],
                    easing: .bezier(.ease),
                    duration: 0.1,
                    delay: 0.2
                )
            ]
        )

        try player.play(pulse, on: target)
        player.cancel(target: target.id)

        try await Task.sleep(for: .milliseconds(250))

        #expect(target.values.scale == 0.8)
        #expect(!player.isPlaying(target: target.id))
    }

    @Test("PulsePlayer는 TargetID가 다른 재생 요청을 거절한다")
    @MainActor
    func playerRejectsMismatchedTarget() {
        let target = PulseTarget(id: TargetID("hero-card"))
        let player = PulsePlayer()
        let pulse = Pulse(
            target: TargetID("title"),
            motions: [
                Motion(
                    properties: [.opacity(from: 0, to: 1)],
                    easing: .spring(.basic)
                )
            ]
        )

        #expect(throws: PulsePlayerError.targetMismatch(
            pulseTarget: TargetID("title"),
            target: TargetID("hero-card")
        )) {
            try player.play(pulse, on: target)
        }
    }

    private func scheduleError(for pulse: Pulse) -> PulseScheduleError? {
        do {
            _ = try pulse.makeSchedule()
            return nil
        } catch let error as PulseScheduleError {
            return error
        } catch {
            return nil
        }
    }
}
