import Foundation
import Testing
@testable import PulseCore

/// 재생 준비 때 한 번 계산해 저장한 값(정착 시각 · Spring 곡선)이 새로 계산한 값과 같은지 봅니다.
struct PlanPreparationTests {
    private static let springs: [Easing.Spring] = [.quick, .basic, .small, .medium, .large, .slow]
    private static let durations: [Double?] = [nil, 0.2, 0.5, 1.0]

    @Test("Spring Segment는 길이로 만든 곡선을 한 번 저장하고, Bezier Segment는 저장하지 않는다")
    func segmentStoresSpringCurveOnce() throws {
        for token in Self.springs {
            for duration in Self.durations {
                let segment = try onlySegment(easing: .spring(token), duration: duration)
                #expect(segment.springCurve == SpringCurve(token, duration: segment.length.timeInterval))
            }
        }

        let bezier = try onlySegment(easing: .bezier(.out), duration: 0.3)
        #expect(bezier.springCurve == nil)
    }

    @Test("저장한 곡선의 정착 길이와 진행도는 새로 만든 곡선의 값과 같다")
    func storedCurveMatchesFreshCurve() throws {
        for token in Self.springs {
            for duration in Self.durations {
                let segment = try onlySegment(easing: .spring(token), duration: duration)
                let fresh = SpringCurve(token, duration: segment.length.timeInterval)

                #expect(segment.settleLength == fresh.settlingTime)
                for step in 0...240 {
                    let elapsed = Double(step) / 120
                    #expect(segment.progress(elapsed: elapsed) == fresh.value(at: elapsed))
                }
            }
        }
    }

    @Test("Plan의 정착 시각은 모든 Segment를 훑어 구한 값과 같다")
    func settleDurationMatchesScan() throws {
        let timeline = Timeline {
            stagger(interval: 0.03) {
                for (index, easing) in [Easing.spring(.basic), .spring(.large), .bezier(.out)].enumerated() {
                    Pulse(target: TargetID("row-\(index)"), motions: [
                        Motion(properties: [.opacity(from: 0, to: 1)], easing: easing, duration: 0.3),
                    ])
                }
            }
        }
        let plans = [
            try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: timeline)),
            try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(
                target: "loop",
                playCount: .infinite,
                motions: [Motion(properties: [.scale(from: 1, to: 1.1)], easing: .spring(.medium))]
            ))),
            MotionPlan(tracks: [:], duration: .zero),
        ]

        for plan in plans {
            #expect(plan.settleDuration == scannedSettleDuration(of: plan))
        }
        #expect(plans[1].repeatsForever)
        #expect(plans[2].settleDuration == .zero)
    }

    private func onlySegment(easing: Easing, duration: Double?) throws -> MotionPlan.Segment {
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(
            target: "card",
            motions: [Motion(properties: [.opacity(from: 0, to: 1)], easing: easing, duration: duration)]
        )))
        return try #require(plan.tracks["card"]?.first)
    }

    /// 고치기 전 계산 프로퍼티와 같은 식입니다. 저장한 값과 비교하는 기준이에요.
    private func scannedSettleDuration(of plan: MotionPlan) -> Duration {
        var latest = plan.duration
        for segments in plan.tracks.values {
            for segment in segments {
                let settle = segment.start + .seconds(segment.settleLength)
                if settle > latest {
                    latest = settle
                }
            }
        }
        return latest
    }
}
