import Pulse

private enum BenchmarkScenario: String, CaseIterable {
    case noConflict = "no-conflict"
    case conflictAtEnd = "conflict-at-end"
}

private let inputSizes = [10, 100, 1_000, 10_000]
private let iterationCount = 5
private let clock = ContinuousClock()

print("scenario,motion_count,iterations,median_ms")

for scenario in BenchmarkScenario.allCases {
    for inputSize in inputSizes {
        let timeline = makeTimeline(
            motionCount: inputSize,
            scenario: scenario
        )
        var samples: [Double] = []

        for _ in 0..<iterationCount {
            let start = clock.now

            switch scenario {
            case .noConflict:
                let schedule = try timeline.makeSchedule()
                precondition(schedule.motions.count == inputSize)
            case .conflictAtEnd:
                do {
                    _ = try timeline.makeSchedule()
                    preconditionFailure("Expected a conflict at the end of the schedule.")
                } catch TimelineScheduleError.conflictingMotions {
                    break
                }
            }

            samples.append(milliseconds(from: start.duration(to: clock.now)))
        }

        samples.sort()
        let median = samples[samples.count / 2]
        print("\(scenario.rawValue),\(inputSize),\(iterationCount),\(format(median))")
    }
}

private func makeTimeline(
    motionCount: Int,
    scenario: BenchmarkScenario
) -> Timeline {
    let nodes = (0..<motionCount).map { index in
        let targetIndex: Int

        if scenario == .conflictAtEnd, index == motionCount - 1 {
            targetIndex = motionCount - 2
        } else {
            targetIndex = index
        }

        let pulse = Pulse(target: TargetID("target-\(targetIndex)")) {
            Motion(
                properties: [.opacity(from: 0, to: 1)],
                easing: .bezier(.ease),
                duration: 0.1
            )
        }

        return TimelineNode.pulse(pulse)
    }

    return Timeline {
        TimelineNode.parallel(nodes)
    }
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
