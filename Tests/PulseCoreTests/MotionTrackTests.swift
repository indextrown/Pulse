import Testing
@testable import PulseCore

/// `MotionTrack`이 Target 하나의 Motion 목록을 시각으로 샘플링하는지 확인합니다.
struct MotionTrackTests {
    @Test("시작 전과 0초는 첫 Motion의 시작값, 정착 시간 뒤는 끝값이다")
    func samplesStartAndEnd() {
        let track = MotionTrack(motions: AnimateTransition.slide.motions)

        #expect(track.isValid)
        #expect(track.settleDuration == 0.25)
        #expect(track.values(at: -1) == MotionValues(opacity: 0, translateY: 16))
        #expect(track.values(at: 0) == MotionValues(opacity: 0, translateY: 16))
        #expect(track.values(at: 0.25) == MotionValues())
        #expect(track.values(at: 10) == MotionValues())
    }

    @Test("중간 시각은 Plan의 sample과 같은 값이다")
    func matchesPlanSample() throws {
        let motions = [
            Motion(properties: [.scale(from: 0.8, to: 1)], easing: .spring(.medium)),
            Motion(properties: [.rotation(from: 0, to: 10)], easing: .bezier(.ease), duration: 0.2)
        ]
        let track = MotionTrack(motions: motions)
        let target = TargetID("t")
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(target: target, motions: motions)))

        for time in stride(from: 0.0, through: 1.2, by: 0.05) {
            #expect(track.values(at: time) == plan.sample(target, at: .seconds(time)))
        }
        #expect(track.settleDuration == plan.settleDuration.timeInterval)
    }

    @Test("동작 줄이기에서는 투명도만 시간대로 바뀌고 위치는 끝값이다")
    func reducingMotionKeepsOpacity() {
        let track = MotionTrack(motions: AnimateTransition.slide.motions)

        let values = track.values(at: 0, reducingMotion: true)

        #expect(values.opacity == 0)
        #expect(values.translateY == 0)
    }

    @Test("유효하지 않은 Motion이면 값을 바꾸지 않는 빈 Track이다")
    func invalidMotionsAreIdentity() {
        let track = MotionTrack(motions: [Motion(properties: [], easing: .bezier(.ease), duration: 0.2)])

        #expect(!track.isValid)
        #expect(track.settleDuration == 0)
        #expect(track.values(at: 0.1) == MotionValues())
    }
}
