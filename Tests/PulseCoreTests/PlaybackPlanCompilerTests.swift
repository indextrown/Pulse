import Foundation
import Testing
@testable import PulseCore

struct PlaybackPlanCompilerTests {
    @Test("Pulse Compiler는 Delay와 Duration을 절대 Offset으로 정규화한다")
    func pulseCompilerNormalizesOffsetsAndDurations() throws {
        let targetID = TargetID("hero")
        let pulse = Pulse(target: targetID) {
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

        let plan = try PlaybackPlanCompiler.compile(
            PlaybackDefinitionSnapshot(pulse: pulse)
        )
        let track = try #require(plan.tracks[targetID])

        #expect(plan.targetIDs == [targetID])
        #expect(track.map(\.declarationIndex) == [0, 1, 2])
        #expect(timesMatch(
            track.map(\.start.timeInterval),
            [0.1, 0.35, 0.85]
        ))
        #expect(timesMatch(
            track.map(\.length.timeInterval),
            [0.2, Easing.Spring.basic.defaultDuration, 0.3]
        ))
        #expect(timeMatches(try #require(track.last).end.timeInterval, 1.15))
        #expect(timeMatches(plan.duration.timeInterval, 1.15))
    }

    @Test("같은 Definition Snapshot은 동일한 MotionPlan을 만든다")
    func sameDefinitionProducesSamePlan() throws {
        let timeline = nestedTimeline()
        let snapshot = PlaybackDefinitionSnapshot(timeline: timeline)

        let first = try PlaybackPlanCompiler.compile(snapshot)
        let second = try PlaybackPlanCompiler.compile(snapshot)

        #expect(first == second)
    }

    @Test("중첩 Timeline은 Serial Parallel Stagger를 절대 Offset으로 해석한다")
    func nestedTimelineResolvesAbsoluteOffsets() throws {
        let plan = try PlaybackPlanCompiler.compile(
            PlaybackDefinitionSnapshot(timeline: nestedTimeline())
        )
        let ordered = plan.orderedSegments

        #expect(ordered.map(\.target) == [
            TargetID("hero"),
            TargetID("hero"),
            TargetID("card"),
            TargetID("first"),
            TargetID("second"),
        ])
        #expect(ordered.map(\.segment.declarationIndex) == [0, 1, 2, 3, 4])
        #expect(timesMatch(
            ordered.map(\.segment.start.timeInterval),
            [0.1, 0.35, 0.6, 0.6, 0.75]
        ))
        #expect(timeMatches(plan.duration.timeInterval, 1))
    }

    @Test("같은 시작 시각의 Segment는 선언 순서를 유지한다")
    func sameStartPreservesDeclarationOrder() throws {
        let timeline = Timeline {
            parallel {
                pulse(target: "third", duration: 0.2)
                pulse(target: "first", duration: 0.2)
                pulse(target: "second", duration: 0.2)
            }
        }

        let plan = try PlaybackPlanCompiler.compile(
            PlaybackDefinitionSnapshot(timeline: timeline)
        )
        let ordered = plan.orderedSegments

        #expect(Set(ordered.map(\.segment.start)) == [.zero])
        #expect(ordered.map(\.target) == [
            TargetID("third"),
            TargetID("first"),
            TargetID("second"),
        ])
        #expect(ordered.map(\.segment.declarationIndex) == [0, 1, 2])
    }

    @Test("깊게 중첩된 관계도 하나의 선언 순서와 시간을 보존한다")
    func deeplyNestedTimelinePreservesOrderAndDuration() throws {
        var node = TimelineNode.pulse(pulse(target: "deep", duration: 0.2))

        for _ in 0..<128 {
            node = .serial([node])
        }

        let timeline = Timeline { node }
        let plan = try PlaybackPlanCompiler.compile(
            PlaybackDefinitionSnapshot(timeline: timeline)
        )
        let segment = try #require(plan.tracks[TargetID("deep")]?.first)

        #expect(plan.orderedSegments.count == 1)
        #expect(segment.declarationIndex == 0)
        #expect(timeMatches(segment.start.timeInterval, 0))
        #expect(timeMatches(plan.duration.timeInterval, 0.2))
    }

    @Test("Compiler는 Motion 오류와 Target을 함께 보존한다")
    func compilerPreservesMotionErrorAndTarget() {
        let targetID = TargetID("invalid")
        let pulse = Pulse(
            target: targetID,
            motions: [
                Motion(
                    properties: [
                        .scale(from: 0.8, to: 1),
                        .scale(from: 1, to: 0.9),
                    ],
                    easing: .spring(.basic)
                ),
            ]
        )

        #expect(throws: PlaybackPlanCompilerError.invalidMotion(
            targetID: targetID,
            error: .duplicateProperty(motionIndex: 0, property: .scale)
        )) {
            try PlaybackPlanCompiler.compile(
                PlaybackDefinitionSnapshot(pulse: pulse)
            )
        }
    }

    @Test("Duration이 없는 Bezier는 Crash 대신 Compile 오류를 반환한다")
    func bezierWithoutDurationReturnsCompileError() {
        let targetID = TargetID("missing-duration")
        let pulse = Pulse(
            target: targetID,
            motions: [
                Motion(
                    properties: [.opacity(from: 0, to: 1)],
                    easing: .bezier(.ease)
                ),
            ]
        )

        #expect(throws: PlaybackPlanCompilerError.invalidMotion(
            targetID: targetID,
            error: .invalidDuration(motionIndex: 0)
        )) {
            try PlaybackPlanCompiler.compile(
                PlaybackDefinitionSnapshot(pulse: pulse)
            )
        }
    }

    @Test("Track은 Plan의 모든 Motion을 시간순으로 한 번씩 포함한다")
    func tracksContainEveryMotionOnceInOrder() throws {
        let plan = try PlaybackPlanCompiler.compile(
            PlaybackDefinitionSnapshot(timeline: nestedTimeline())
        )
        let declarations = plan.tracks.values.flatMap { $0.map(\.declarationIndex) }.sorted()

        #expect(declarations == [0, 1, 2, 3, 4])
        #expect(plan.tracks.values.allSatisfy { track in
            zip(track, track.dropFirst()).allSatisfy { $0.end <= $1.start }
        })
        #expect(plan.duration == plan.tracks.values.compactMap(\.last?.end).max())
    }

    private func nestedTimeline() -> Timeline {
        Timeline {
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
                    pulse(target: "card", duration: 0.4)

                    stagger(interval: 0.1) {
                        pulse(target: "first", duration: 0.2)
                        pulse(target: "second", duration: 0.2, delay: 0.05)
                    }
                }
            }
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

        return zip(actual, expected).allSatisfy(timeMatches)
    }

    private func timeMatches(_ actual: Double, _ expected: Double) -> Bool {
        abs(actual - expected) < 0.000_001
    }
}
