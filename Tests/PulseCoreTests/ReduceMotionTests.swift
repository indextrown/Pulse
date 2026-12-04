import Foundation
import Testing
@testable import PulseCore

/// 동작 줄이기에서 투명도만 시간표대로 바꾸고 움직임 값은 끝값으로 고정하는지 확인합니다.
@MainActor
struct ReduceMotionTests {
    private let target = TargetID("card")

    private func makePlayback() throws -> PulsePlayback {
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(target: target) {
            Motion(
                properties: [.opacity(from: 0, to: 1), .translateY(from: 16, to: 0), .scale(from: 0.9, to: 1)],
                easing: .bezier(.out),
                duration: 0.3
            )
            Motion(properties: [.translateX(from: 0, to: 24)], easing: .bezier(.ease), duration: 0.2)
        }))
        return PulsePlayback(plan: plan, required: [target])
    }

    @Test("replacingMovement는 투명도를 남기고 나머지 값을 바꾼다")
    func replacingMovementKeepsOpacity() {
        let current = MotionValues(opacity: 0.3, scale: 0.9, translateX: 4, translateY: 16)
        let settled = MotionValues(opacity: 1, scale: 1, translateX: 24, translateY: 0)

        #expect(current.replacingMovement(with: settled) == MotionValues(opacity: 0.3, scale: 1, translateX: 24, translateY: 0))
    }

    @Test("원점 전에도 움직임 값은 끝값이고 투명도는 시작값이다")
    func armedDrawsSettledMovement() throws {
        let playback = try makePlayback()

        let values = playback.values(for: target, frame: .zero, reducingMotion: true)

        #expect(values == MotionValues(opacity: 0, scale: 1, translateX: 24, translateY: 0))
    }

    @Test("동작 줄이기를 끄면 시작값을 그대로 그린다")
    func defaultDrawsStartValues() throws {
        let playback = try makePlayback()

        let values = playback.values(for: target, frame: .zero)

        #expect(values == MotionValues(opacity: 0, scale: 0.9, translateX: 0, translateY: 16))
    }
}
