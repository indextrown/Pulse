import Foundation
import Testing
@testable import PulseCore

/// 재생이 끝나면 완료 핸들러와 `completion`이 끝난 상태를 다음 런루프에 전달하는지 확인합니다.
@MainActor
struct CompletionTests {
    private let target = TargetID("card")

    private func makePlayback() throws -> PulsePlayback {
        let plan = try MotionPlan.compile(PlaybackDefinitionSnapshot(pulse: Pulse(target: target) {
            Motion(properties: [.opacity(from: 0, to: 1)], easing: .bezier(.out), duration: 0.1)
        }))
        return PulsePlayback(plan: plan, required: [target])
    }

    /// 원점(33.4ms)을 잡고 0.1초 Motion이 끝날 때까지 16.7ms 간격 프레임을 넣습니다.
    private func runToEnd(_ playback: PulsePlayback) {
        for frame in stride(from: 0, through: 200_000, by: 16_700) {
            _ = playback.frame(target: target, timestamp: .microseconds(frame))
        }
    }

    @Test("끝까지 재생하면 완료 핸들러가 다음 런루프에 finished를 받는다")
    func handlerReceivesFinished() async throws {
        let playback = try makePlayback()
        var received: [PulsePlayback.State] = []
        playback.onCompletion { received.append($0) }

        runToEnd(playback)
        #expect(playback.state == .finished)
        #expect(received.isEmpty)

        let state = await playback.completion
        #expect(state == .finished)
        #expect(received == [.finished])
    }

    @Test("취소하면 완료 핸들러가 cancelled를 받는다")
    func handlerReceivesCancelled() async throws {
        let playback = try makePlayback()

        playback.cancel()

        #expect(await playback.completion == .cancelled)
        #expect(playback.isCompleted)
    }

    @Test("이미 끝난 재생에 등록한 핸들러도 불린다")
    func lateRegistrationIsDelivered() async throws {
        let playback = try makePlayback()
        runToEnd(playback)

        var received: PulsePlayback.State?
        playback.onCompletion { received = $0 }
        _ = await playback.completion

        #expect(received == .finished)
    }

    @Test("끝나지 않은 재생은 완료 핸들러를 부르지 않는다")
    func runningDoesNotComplete() async throws {
        let playback = try makePlayback()
        var called = false
        playback.onCompletion { _ in called = true }

        for frame in stride(from: 0, through: 50_100, by: 16_700) {
            _ = playback.frame(target: target, timestamp: .microseconds(frame))
        }
        await Task.yield()

        #expect(playback.state == .running)
        #expect(!called)
        #expect(!playback.isCompleted)
    }
}
