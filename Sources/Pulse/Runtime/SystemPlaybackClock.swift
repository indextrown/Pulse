/// `ContinuousClock`을 Playback Scheduler의 시간 계약으로 변환합니다.
///
/// 시스템 시각 변경의 영향을 받지 않으며 Clock 대기 중 MainActor Thread를 점유하지 않습니다.
struct SystemPlaybackClock: PlaybackClock {
    private let clock: ContinuousClock
    private let reference: ContinuousClock.Instant

    init() {
        let clock = ContinuousClock()
        self.clock = clock
        self.reference = clock.now
    }

    func now() async -> Duration {
        reference.duration(to: clock.now)
    }

    func sleep(until deadline: Duration) async throws {
        try await clock.sleep(until: reference.advanced(by: deadline))
    }
}
