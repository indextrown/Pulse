import Foundation
import Testing
@testable import Pulse

struct RuntimeContractTests {
    @Test("Pulse Schedule은 Delay와 Easing Duration을 Golden Data로 보존한다")
    func pulseScheduleMatchesGoldenData() throws {
        let pulse = Pulse(target: TargetID("hero-card")) {
            motion(duration: 0.2, delay: 0.1)
            Motion(
                properties: [.scale(from: 0.9, to: 1)],
                easing: .spring(.basic),
                delay: 0.05
            )
            Motion(
                properties: [.translateY(from: 8, to: 0)],
                easing: .spring(.quick),
                duration: 0.3
            )
        }

        let schedule = try pulse.makeSchedule()
        let actual = schedule.motions.map {
            GoldenMotion(
                target: schedule.target,
                startTime: $0.startTime,
                duration: $0.duration,
                endTime: $0.endTime,
                declarationIndex: nil
            )
        }
        let expected = [
            GoldenMotion(
                target: TargetID("hero-card"),
                startTime: 0.1,
                duration: 0.2,
                endTime: 0.3,
                declarationIndex: nil
            ),
            GoldenMotion(
                target: TargetID("hero-card"),
                startTime: 0.35,
                duration: Easing.Spring.basic.defaultDuration,
                endTime: 0.85,
                declarationIndex: nil
            ),
            GoldenMotion(
                target: TargetID("hero-card"),
                startTime: 0.85,
                duration: 0.3,
                endTime: 1.15,
                declarationIndex: nil
            ),
        ]

        #expect(goldenMotionsMatch(actual, expected))
        #expect(timesMatch(schedule.totalDuration, 1.15))
    }

    @Test("중첩 Timeline Schedule은 절대 시각과 선언 순서를 Golden Data로 보존한다")
    func nestedTimelineScheduleMatchesGoldenData() throws {
        let timeline = Timeline {
            serial {
                Pulse(target: TargetID("hero")) {
                    motion(duration: 0.2, delay: 0.1)
                    Motion(
                        properties: [.scale(from: 0.95, to: 1)],
                        easing: .spring(.quick),
                        delay: 0.05
                    )
                }

                parallel {
                    Pulse(target: TargetID("card")) {
                        motion(duration: 0.4)
                    }

                    stagger(interval: 0.1) {
                        Pulse(target: TargetID("first")) {
                            motion(duration: 0.2)
                        }
                        Pulse(target: TargetID("second")) {
                            motion(duration: 0.2, delay: 0.05)
                        }
                    }
                }
            }
        }

        let schedule = try timeline.makeSchedule()
        let actual = schedule.motions.map {
            GoldenMotion(
                target: $0.target,
                startTime: $0.startTime,
                duration: $0.duration,
                endTime: $0.endTime,
                declarationIndex: $0.declarationIndex
            )
        }
        let expected = [
            GoldenMotion(
                target: TargetID("hero"),
                startTime: 0.1,
                duration: 0.2,
                endTime: 0.3,
                declarationIndex: 0
            ),
            GoldenMotion(
                target: TargetID("hero"),
                startTime: 0.35,
                duration: Easing.Spring.quick.defaultDuration,
                endTime: 0.6,
                declarationIndex: 1
            ),
            GoldenMotion(
                target: TargetID("card"),
                startTime: 0.6,
                duration: 0.4,
                endTime: 1,
                declarationIndex: 2
            ),
            GoldenMotion(
                target: TargetID("first"),
                startTime: 0.6,
                duration: 0.2,
                endTime: 0.8,
                declarationIndex: 3
            ),
            GoldenMotion(
                target: TargetID("second"),
                startTime: 0.75,
                duration: 0.2,
                endTime: 0.95,
                declarationIndex: 4
            ),
        ]

        #expect(goldenMotionsMatch(actual, expected))
        #expect(timesMatch(schedule.totalDuration, 1))
    }

    @Test("Motion 검증 오류는 Motion과 Property 위치를 보존한다")
    func invalidMotionErrorsMatchContract() {
        let cases: [(Pulse, PulseScheduleError)] = [
            (
                Pulse(
                    target: TargetID("empty"),
                    motions: [Motion(properties: [], easing: .spring(.basic))]
                ),
                .emptyProperties(motionIndex: 0)
            ),
            (
                Pulse(
                    target: TargetID("delay"),
                    motions: [
                        Motion(
                            properties: [.opacity(from: 0, to: 1)],
                            easing: .spring(.basic),
                            delay: .infinity
                        ),
                    ]
                ),
                .invalidDelay(motionIndex: 0)
            ),
            (
                Pulse(
                    target: TargetID("duration"),
                    motions: [
                        Motion(
                            properties: [.opacity(from: 0, to: 1)],
                            easing: .spring(.basic),
                            duration: .nan
                        ),
                    ]
                ),
                .invalidDuration(motionIndex: 0)
            ),
            (
                Pulse(
                    target: TargetID("duplicate"),
                    motions: [
                        Motion(
                            properties: [
                                .scale(from: 0.8, to: 1),
                                .scale(from: 1, to: 0.9),
                            ],
                            easing: .spring(.basic)
                        ),
                    ]
                ),
                .duplicateProperty(motionIndex: 0, property: .scale)
            ),
            (
                Pulse(
                    target: TargetID("value"),
                    motions: [
                        Motion(
                            properties: [.translateX(from: -.infinity, to: 0)],
                            easing: .spring(.basic)
                        ),
                    ]
                ),
                .invalidPropertyValue(motionIndex: 0, property: .translateX)
            ),
        ]

        for (pulse, expectedError) in cases {
            #expect(throws: expectedError) {
                try pulse.makeSchedule()
            }
        }
    }

    @Test("Timeline 충돌 오류는 원래 선언 인덱스를 보존한다")
    func conflictErrorMatchesDeclarationOrder() {
        let timeline = Timeline {
            parallel {
                Pulse(target: TargetID("first")) {
                    motion(duration: 0.5)
                }
                Pulse(target: TargetID("hero")) {
                    motion(duration: 0.4, delay: 0.2)
                }
                Pulse(target: TargetID("third")) {
                    motion(duration: 0.5)
                }
                Pulse(target: TargetID("hero")) {
                    motion(duration: 0.4, delay: 0.3)
                }
            }
        }

        #expect(throws: TimelineScheduleError.conflictingMotions(
            target: TargetID("hero"),
            firstDeclarationIndex: 1,
            secondDeclarationIndex: 3
        )) {
            try timeline.makeSchedule()
        }
    }

    @Test("Runtime 선택은 V2가 기본이며 Legacy로 명시적으로 되돌릴 수 있다")
    func runtimeSelectionIsScopedAndDoesNotFallback() {
        #expect(PlaybackRuntimeSelector.mode == .runtimeV2)
        #expect(PlaybackRuntimeSelector.configuredMode(
            arguments: [],
            environment: [:]
        ) == .runtimeV2)
        #expect(PlaybackRuntimeSelector.configuredMode(
            arguments: ["-PulseRuntimeLegacy"],
            environment: [:]
        ) == .legacy)
        #expect(PlaybackRuntimeSelector.configuredMode(
            arguments: [],
            environment: ["PULSE_RUNTIME": "legacy"]
        ) == .legacy)
        #expect(PlaybackRuntimeSelector.configuredMode(
            arguments: ["-PulseRuntimeLegacy", "-PulseRuntimeV2"],
            environment: ["PULSE_RUNTIME": "v2"]
        ) == .legacy)

        var selectedModes: [PlaybackRuntimeMode] = []
        PlaybackRuntimeSelector.withMode(.legacy) {
            PlaybackRuntimeSelector.run(
                legacy: {
                    selectedModes.append(.legacy)
                },
                runtimeV2: {
                    selectedModes.append(.runtimeV2)
                }
            )
        }

        #expect(selectedModes == [.legacy])
        #expect(PlaybackRuntimeSelector.mode == .runtimeV2)

        var didRunLegacy = false
        #expect(throws: PlaybackRuntimeSelectionError.unavailable(.runtimeV2)) {
            try PlaybackRuntimeSelector.withMode(.runtimeV2) {
                try PlaybackRuntimeSelector.run(
                    legacy: {
                        didRunLegacy = true
                    },
                    runtimeV2: {
                        throw PlaybackRuntimeSelectionError.unavailable(.runtimeV2)
                    }
                )
            }
        }
        #expect(!didRunLegacy)
    }

    @Test("Target 하나의 취소는 다른 Target의 재생을 멈추지 않는다")
    @MainActor
    func cancellingOneTargetKeepsOtherTargetPlaying() async throws {
        let cancelledTarget = PulseTarget(id: "cancelled")
        let survivingTarget = PulseTarget(id: "surviving")
        let timeline = Timeline {
            parallel {
                Pulse(target: cancelledTarget) {
                    motion(from: 0, to: 0.4, duration: 0.01)
                    motion(from: 0.4, to: 0.9, duration: 0.01, delay: 0.15)
                }
                Pulse(target: survivingTarget) {
                    motion(from: 0, to: 0.8, duration: 0.01, delay: 0.08)
                }
            }
        }

        timeline.play()
        try await waitUntilOpacityBecomes(0.4, on: cancelledTarget)
        cancelledTarget.cancel()
        try await waitUntilPlaybackFinishes(survivingTarget)
        try await Task.sleep(for: .milliseconds(100))

        #expect(cancelledTarget.values.opacity == 0.4)
        #expect(!cancelledTarget.isPlaying)
        #expect(survivingTarget.values.opacity == 0.8)
        #expect(!survivingTarget.isPlaying)
    }

    @Test("해제된 Target의 Event는 건너뛰고 다른 Target은 계속 재생한다")
    @MainActor
    func releasedTargetDoesNotStopTimeline() async throws {
        var releasedTarget: PulseTarget? = PulseTarget(id: "released")
        let survivingTarget = PulseTarget(id: "surviving")
        let releasedStorage = WeakReference(releasedTarget!.resolvedStorage)
        let timeline = Timeline {
            parallel {
                Pulse(target: releasedTarget!) {
                    motion(from: 0, to: 1, duration: 0.01, delay: 0.08)
                }
                Pulse(target: survivingTarget) {
                    motion(from: 0, to: 0.7, duration: 0.01, delay: 0.08)
                }
            }
        }

        timeline.play()
        releasedTarget = nil
        try await waitUntilPlaybackFinishes(survivingTarget)

        #expect(releasedStorage.value == nil)
        #expect(survivingTarget.values.opacity == 0.7)
        #expect(!survivingTarget.isPlaying)
    }

    private func motion(
        from: Double = 0,
        to: Double = 1,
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

    private func goldenMotionsMatch(
        _ actual: [GoldenMotion],
        _ expected: [GoldenMotion]
    ) -> Bool {
        guard actual.count == expected.count else {
            return false
        }

        return zip(actual, expected).allSatisfy { actual, expected in
            actual.target == expected.target
                && timesMatch(actual.startTime, expected.startTime)
                && timesMatch(actual.duration, expected.duration)
                && timesMatch(actual.endTime, expected.endTime)
                && actual.declarationIndex == expected.declarationIndex
        }
    }

    private func timesMatch(_ actual: Double, _ expected: Double) -> Bool {
        abs(actual - expected) < 0.000_001
    }

    @MainActor
    private func waitUntilPlaybackFinishes(_ target: PulseTarget) async throws {
        for _ in 0..<100 {
            guard target.isPlaying else {
                return
            }

            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @MainActor
    private func waitUntilOpacityBecomes(
        _ opacity: Double,
        on target: PulseTarget
    ) async throws {
        for _ in 0..<100 {
            guard target.values.opacity != opacity else {
                return
            }

            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

private struct GoldenMotion {
    let target: TargetID
    let startTime: TimeInterval
    let duration: TimeInterval
    let endTime: TimeInterval
    let declarationIndex: Int?
}

private final class WeakReference<Value: AnyObject> {
    private(set) weak var value: Value?

    init(_ value: Value) {
        self.value = value
    }
}
