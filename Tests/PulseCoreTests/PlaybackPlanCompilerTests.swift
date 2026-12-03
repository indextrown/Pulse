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
        #expect(track.targetID == targetID)
        #expect(track.motions.map(\.motionIndex) == [0, 1, 2])
        #expect(track.motions.map(\.declarationIndex) == [0, 1, 2])
        #expect(timesMatch(
            track.motions.map(\.startOffset.timeInterval),
            [0.1, 0.35, 0.85]
        ))
        #expect(timesMatch(
            track.motions.map(\.duration.timeInterval),
            [0.2, Easing.Spring.basic.defaultDuration, 0.3]
        ))
        #expect(timeMatches(track.endOffset.timeInterval, 1.15))
        #expect(timeMatches(plan.totalDuration.timeInterval, 1.15))
    }

    @Test("같은 Definition Snapshot은 동일한 Playback Plan을 만든다")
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
        let motions = plan.startBatches.flatMap(\.motions)

        #expect(motions.map(\.targetID) == [
            TargetID("hero"),
            TargetID("hero"),
            TargetID("card"),
            TargetID("first"),
            TargetID("second"),
        ])
        #expect(motions.map(\.declarationIndex) == [0, 1, 2, 3, 4])
        #expect(timesMatch(
            motions.map(\.startOffset.timeInterval),
            [0.1, 0.35, 0.6, 0.6, 0.75]
        ))
        #expect(timesMatch(
            plan.startBatches.map(\.offset.timeInterval),
            [0.1, 0.35, 0.6, 0.75]
        ))
        #expect(plan.startBatches[2].motions.map(\.declarationIndex) == [2, 3])
        #expect(timeMatches(plan.totalDuration.timeInterval, 1))
    }

    @Test("같은 Offset의 Start Batch는 선언 순서를 유지한다")
    func startBatchPreservesDeclarationOrder() throws {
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
        let batch = try #require(plan.startBatches.first)

        #expect(plan.startBatches.count == 1)
        #expect(batch.motions.map(\.targetID) == [
            TargetID("third"),
            TargetID("first"),
            TargetID("second"),
        ])
        #expect(batch.motions.map(\.declarationIndex) == [0, 1, 2])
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
        let motion = try #require(plan.startBatches.first?.motions.first)

        #expect(motion.declarationIndex == 0)
        #expect(motion.motionIndex == 0)
        #expect(timeMatches(motion.startOffset.timeInterval, 0))
        #expect(timeMatches(plan.totalDuration.timeInterval, 0.2))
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

    @Test("Track과 Batch는 Plan의 모든 Motion을 각각 한 번 포함한다")
    func tracksAndBatchesContainEveryMotionOnce() throws {
        let plan = try PlaybackPlanCompiler.compile(
            PlaybackDefinitionSnapshot(timeline: nestedTimeline())
        )
        let trackMotions = plan.tracks.values.flatMap(\.motions)
        let batchMotions = plan.startBatches.flatMap(\.motions)
        let trackDeclarations = trackMotions.map(\.declarationIndex).sorted()
        let batchDeclarations = batchMotions.map(\.declarationIndex).sorted()

        #expect(trackDeclarations == [0, 1, 2, 3, 4])
        #expect(batchDeclarations == trackDeclarations)
        #expect(plan.targetIDs == Set(plan.tracks.keys))
        #expect(plan.tracks.values.allSatisfy { track in
            track.motions.first == track.firstMotion
                && track.motions.last?.endOffset == track.endOffset
                && track.motions.allSatisfy { $0.targetID == track.targetID }
        })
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
