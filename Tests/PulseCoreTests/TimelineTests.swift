import Testing
@testable import PulseCore

struct TimelineTests {
    @Test("Serial은 앞 Pulse가 끝난 뒤 다음 Pulse를 시작한다")
    func serialStartsNextPulseAfterPreviousPulse() throws {
        let first = pulse(
            target: "first",
            duration: 0.2,
            delay: 0.1
        )
        let second = pulse(target: "second", duration: 0.4)

        let schedule = try Timeline {
            serial {
                first
                second
            }
        }
        .makeSchedule()

        #expect(timesMatch(schedule.motions.map(\.startTime), [0.1, 0.3]))
        #expect(timesMatch(schedule.motions.map(\.endTime), [0.3, 0.7]))
        #expect(abs(schedule.totalDuration - 0.7) < 0.000_001)
    }

    @Test("Parallel은 서로 다른 Target의 Pulse를 같은 시점에 시작한다")
    func parallelStartsPulsesTogether() throws {
        let schedule = try Timeline {
            parallel {
                pulse(target: "first", duration: 0.2)
                pulse(target: "second", duration: 0.5)
            }
        }
        .makeSchedule()

        #expect(schedule.motions.map(\.startTime) == [0, 0])
        #expect(schedule.motions.map(\.declarationIndex) == [0, 1])
        #expect(schedule.totalDuration == 0.5)
    }

    @Test("Stagger는 각 Pulse의 시작 시점을 일정한 간격으로 늦춘다")
    func staggerOffsetsEachPulseStartTime() throws {
        let schedule = try Timeline {
            stagger(interval: 0.1) {
                pulse(target: "first", duration: 0.2)
                pulse(target: "second", duration: 0.2)
                pulse(target: "third", duration: 0.2)
            }
        }
        .makeSchedule()

        #expect(timesMatch(schedule.motions.map(\.startTime), [0, 0.1, 0.2]))
        #expect(timesMatch(schedule.motions.map(\.endTime), [0.2, 0.3, 0.4]))
        #expect(schedule.totalDuration == 0.4)
    }

    @Test("중첩된 Timeline은 자식 묶음의 전체 시간을 다음 시작 시점에 반영한다")
    func nestedTimelineResolvesChildGroupDuration() throws {
        let schedule = try Timeline {
            serial {
                parallel {
                    pulse(target: "title", duration: 0.2)
                    pulse(target: "card", duration: 0.5)
                }

                stagger(interval: 0.1) {
                    pulse(target: "first-button", duration: 0.2)
                    pulse(target: "second-button", duration: 0.2)
                }
            }
        }
        .makeSchedule()

        #expect(timesMatch(schedule.motions.map(\.startTime), [0, 0, 0.5, 0.6]))
        #expect(schedule.motions.map(\.declarationIndex) == [0, 1, 2, 3])
        #expect(abs(schedule.totalDuration - 0.8) < 0.000_001)
    }

    @Test("같은 Target의 Motion 구간이 겹치면 시간표 생성을 거절한다")
    func overlappingMotionsOnSameTargetAreRejected() {
        let timeline = Timeline {
            parallel {
                pulse(target: "hero-card", duration: 0.4)
                pulse(target: "hero-card", duration: 0.2)
            }
        }

        #expect(throws: TimelineScheduleError.conflictingMotions(
            target: TargetID("hero-card"),
            firstDeclarationIndex: 0,
            secondDeclarationIndex: 1
        )) {
            try timeline.makeSchedule()
        }
    }

    @Test("같은 Target의 Motion 구간이 맞닿으면 연속 실행을 허용한다")
    func touchingMotionsOnSameTargetAreAllowed() throws {
        let schedule = try Timeline {
            serial {
                pulse(target: "hero-card", duration: 0.2)
                pulse(target: "hero-card", duration: 0.3)
            }
        }
        .makeSchedule()

        #expect(schedule.motions.map(\.startTime) == [0, 0.2])
        #expect(schedule.totalDuration == 0.5)
    }

    @Test("같은 Target의 Pulse 구간이 겹쳐도 실제 Motion 구간이 다르면 허용한다")
    func nonOverlappingMotionWindowsOnSameTargetAreAllowed() throws {
        let first = Pulse(
            target: TargetID("hero-card"),
            motions: [
                motion(duration: 0.1),
                motion(duration: 0.1, delay: 0.3)
            ]
        )
        let second = Pulse(
            target: TargetID("hero-card"),
            motions: [
                motion(duration: 0.2, delay: 0.15)
            ]
        )

        let schedule = try Timeline {
            parallel {
                first
                second
            }
        }
        .makeSchedule()

        #expect(timesMatch(schedule.motions.map(\.startTime), [0, 0.15, 0.4]))
        #expect(timesMatch(schedule.motions.map(\.endTime), [0.1, 0.35, 0.5]))
    }

    @Test("Timeline은 빈 묶음과 유효하지 않은 Stagger 간격을 거절한다")
    func invalidTimelineDescriptionsAreRejected() {
        let emptyTimeline = Timeline {}
        let emptyParallel = Timeline { parallel {} }
        let invalidStagger = Timeline {
            stagger(interval: -.infinity) {
                pulse(target: "hero-card", duration: 0.2)
            }
        }

        #expect(throws: TimelineScheduleError.emptyGroup(.serial)) {
            try emptyTimeline.makeSchedule()
        }
        #expect(throws: TimelineScheduleError.emptyGroup(.parallel)) {
            try emptyParallel.makeSchedule()
        }
        #expect(throws: TimelineScheduleError.invalidStaggerInterval) {
            try invalidStagger.makeSchedule()
        }
    }

    @Test("Timeline은 Pulse 시간표 오류와 Target을 함께 전달한다")
    func invalidPulseErrorIncludesTarget() {
        let invalidPulse = Pulse(
            target: TargetID("hero-card"),
            motions: [
                Motion(properties: [], easing: .spring(.basic))
            ]
        )
        let timeline = Timeline { invalidPulse }

        #expect(throws: TimelineScheduleError.invalidPulse(
            target: TargetID("hero-card"),
            error: .emptyProperties(motionIndex: 0)
        )) {
            try timeline.makeSchedule()
        }
    }

    private func pulse(
        target: String,
        duration: Double,
        delay: Double = 0
    ) -> Pulse {
        Pulse(
            target: TargetID(target),
            motions: [motion(duration: duration, delay: delay)]
        )
    }

    private func motion(
        duration: Double,
        delay: Double = 0
    ) -> Motion {
        Motion(
            properties: [.opacity(from: 0, to: 1)],
            easing: .bezier(.ease),
            duration: duration,
            delay: delay
        )
    }

    private func timesMatch(
        _ actual: [Double],
        _ expected: [Double]
    ) -> Bool {
        guard actual.count == expected.count else {
            return false
        }

        return zip(actual, expected).allSatisfy {
            abs($0 - $1) < 0.000_001
        }
    }
}
