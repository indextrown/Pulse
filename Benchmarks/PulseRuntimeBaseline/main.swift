import Foundation
import Pulse

private enum BenchmarkScenario: String, CaseIterable {
    case baselineNoConflict = "baseline-no-conflict"
    case baselineConflictAtEnd = "baseline-conflict-at-end"
    case noConflict = "no-conflict"
    case conflictAtEnd = "conflict-at-end"
    case deepSerial = "deep-serial"
    case wideParallel = "wide-parallel"
    case stagger = "stagger"
    case sameOffset = "same-offset"
}

private struct BenchmarkWorkload {
    let timeline: Timeline
    let targetCount: Int
    let expectsConflict: Bool
}

private let inputSizes = [
    (motions: 10, targets: 3),
    (motions: 100, targets: 20),
    (motions: 1_000, targets: 100),
    (motions: 10_000, targets: 1_000),
]
private let warmUpCount = 1
private let iterationCount = 5
private let clock = ContinuousClock()

print(
    "runtime,scenario,motion_count,target_count,warmups,iterations,median_ms,min_ms,max_ms"
)

for scenario in BenchmarkScenario.allCases {
    for size in inputSizes {
        let workload = makeWorkload(
            motionCount: size.motions,
            targetCount: size.targets,
            scenario: scenario
        )

        for _ in 0..<warmUpCount {
            compile(workload)
        }

        var samples: [Double] = []
        samples.reserveCapacity(iterationCount)

        for _ in 0..<iterationCount {
            let start = clock.now
            compile(workload)
            samples.append(milliseconds(from: start.duration(to: clock.now)))
        }

        samples.sort()
        let median = samples[samples.count / 2]
        print([
            "runtime-v2",
            scenario.rawValue,
            String(size.motions),
            String(workload.targetCount),
            String(warmUpCount),
            String(iterationCount),
            format(median),
            format(samples[0]),
            format(samples[samples.count - 1]),
        ].joined(separator: ","))
    }
}

private func compile(_ workload: BenchmarkWorkload) {
    do {
        let schedule = try workload.timeline.makeSchedule()
        precondition(!workload.expectsConflict)
        precondition(!schedule.motions.isEmpty)
    } catch TimelineScheduleError.conflictingMotions {
        precondition(workload.expectsConflict)
    } catch {
        preconditionFailure("Unexpected compile error: \(error)")
    }
}

private func makeWorkload(
    motionCount: Int,
    targetCount: Int,
    scenario: BenchmarkScenario
) -> BenchmarkWorkload {
    let root: TimelineNode

    switch scenario {
    case .baselineNoConflict:
        root = .parallel((0..<motionCount).map { index in
            .pulse(makePulse(targetIndex: index, motionCount: 1))
        })
    case .baselineConflictAtEnd:
        root = .parallel((0..<motionCount).map { index in
            let targetIndex = index == motionCount - 1
                ? motionCount - 2
                : index
            return .pulse(makePulse(targetIndex: targetIndex, motionCount: 1))
        })
    case .noConflict:
        root = .serial(makeSingleMotionNodes(
            motionCount: motionCount,
            targetCount: targetCount
        ))
    case .conflictAtEnd:
        root = .parallel([
            .serial(makeSingleMotionNodes(
                motionCount: motionCount - 1,
                targetCount: targetCount
            )),
            .pulse(makePulse(targetIndex: 0, motionCount: 1)),
        ])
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
    case .wideParallel:
        root = .parallel(makeTargetTracks(
            motionCount: motionCount,
            targetCount: targetCount
        ))
    case .stagger:
        root = .stagger(
            interval: 0.000_1,
            makeTargetTracks(
                motionCount: motionCount,
                targetCount: targetCount
            )
        )
    case .sameOffset:
        let firstBatch = (0..<targetCount).map { targetIndex in
            TimelineNode.pulse(makePulse(
                targetIndex: targetIndex,
                motionCount: 1
            ))
        }
        let remainder = makeSingleMotionNodes(
            motionCount: motionCount - targetCount,
            targetCount: targetCount
        )
        root = .serial([
            .parallel(firstBatch),
            .serial(remainder),
        ])
    }

    let effectiveTargetCount: Int
    switch scenario {
    case .baselineNoConflict:
        effectiveTargetCount = motionCount
    case .baselineConflictAtEnd:
        effectiveTargetCount = motionCount - 1
    default:
        effectiveTargetCount = targetCount
    }

    return BenchmarkWorkload(
        timeline: Timeline { root },
        targetCount: effectiveTargetCount,
        expectsConflict: scenario == .conflictAtEnd
            || scenario == .baselineConflictAtEnd
    )
}

private func makeSingleMotionNodes(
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

private func makeTargetTracks(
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

private func makePulse(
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

private func milliseconds(from duration: Duration) -> Double {
    let components = duration.components
    return Double(components.seconds) * 1_000
        + Double(components.attoseconds) / 1_000_000_000_000_000
}

private func format(_ value: Double) -> String {
    let scaled = (value * 1_000).rounded() / 1_000
    return String(scaled)
}
