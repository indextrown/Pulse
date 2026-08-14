import Foundation

@testable import Pulse

enum RuntimeBenchmarkScenario: String, CaseIterable {
    case noConflict = "no-conflict"
    case conflictAtEnd = "conflict-at-end"
    case deepSerial = "deep-serial"
    case wideParallel = "wide-parallel"
    case stagger = "stagger"
    case sameOffset = "same-offset"
}

struct RuntimeBenchmarkWorkload {
    let scenario: RuntimeBenchmarkScenario
    let motionCount: Int
    let targetCount: Int
    let timeline: Timeline
    let definition: PlaybackDefinitionSnapshot
    let expectsConflict: Bool
}

enum RuntimeBenchmarkFixture {
    static let sizes: [(motions: Int, targets: Int)] = [
        (10, 3),
        (100, 20),
        (1_000, 100),
        (10_000, 1_000),
    ]

    static func make(
        motionCount: Int,
        targetCount: Int,
        scenario: RuntimeBenchmarkScenario
    ) -> RuntimeBenchmarkWorkload {
        precondition(motionCount > 0)
        precondition(targetCount > 0 && targetCount <= motionCount)

        let root: TimelineNode

        switch scenario {
        case .noConflict:
            root = .serial(makeSingleMotionNodes(
                motionCount: motionCount,
                targetCount: targetCount
            ))
        case .conflictAtEnd:
            let validPrefix = TimelineNode.serial(
                makeSingleMotionNodes(
                    motionCount: motionCount - 1,
                    targetCount: targetCount
                )
            )
            let conflictingLast = TimelineNode.pulse(
                makePulse(targetIndex: 0, motionCount: 1)
            )
            root = .parallel([validPrefix, conflictingLast])
        case .deepSerial:
            var nested = TimelineNode.serial(
                makeSingleMotionNodes(
                    motionCount: motionCount,
                    targetCount: targetCount
                )
            )

            for _ in 0..<32 {
                nested = .serial([nested])
            }

            root = nested
        case .wideParallel, .sameOffset:
            root = .parallel(
                makeTargetTracks(
                    motionCount: motionCount,
                    targetCount: targetCount
                )
            )
        case .stagger:
            root = .stagger(
                interval: 0.000_1,
                makeTargetTracks(
                    motionCount: motionCount,
                    targetCount: targetCount
                )
            )
        }

        let timeline = Timeline { root }
        return RuntimeBenchmarkWorkload(
            scenario: scenario,
            motionCount: motionCount,
            targetCount: targetCount,
            timeline: timeline,
            definition: PlaybackDefinitionSnapshot(timeline: timeline),
            expectsConflict: scenario == .conflictAtEnd
        )
    }

    private static func makeSingleMotionNodes(
        motionCount: Int,
        targetCount: Int
    ) -> [TimelineNode] {
        (0..<motionCount).map { index in
            .pulse(makePulse(
                targetIndex: index % targetCount,
                motionCount: 1
            ))
        }
    }

    private static func makeTargetTracks(
        motionCount: Int,
        targetCount: Int
    ) -> [TimelineNode] {
        let baseCount = motionCount / targetCount
        let remainder = motionCount % targetCount

        return (0..<targetCount).map { targetIndex in
            .pulse(makePulse(
                targetIndex: targetIndex,
                motionCount: baseCount + (targetIndex < remainder ? 1 : 0)
            ))
        }
    }

    private static func makePulse(
        targetIndex: Int,
        motionCount: Int
    ) -> Pulse {
        Pulse(
            target: TargetID("benchmark-target-\(targetIndex)"),
            motions: (0..<motionCount).map { _ in
                Motion(
                    properties: [.opacity(from: 0, to: 1)],
                    easing: .bezier(.out),
                    duration: 0.001
                )
            }
        )
    }
}
