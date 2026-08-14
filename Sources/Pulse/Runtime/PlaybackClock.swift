/// Playback Scheduler가 사용하는 단조 증가 시간의 최소 계약입니다.
///
/// Clock의 시각은 Clock 인스턴스가 정한 기준점부터의 `Duration`으로 표현합니다. Scheduler는
/// 벽시계와 실제 시간 API를 알지 않고 현재 시각, 절대 Deadline 계산과 비동기 대기만 사용합니다.
protocol PlaybackClock: Sendable {
    /// Clock 기준점부터 현재까지 흐른 단조 증가 시간입니다.
    func now() async -> Duration

    /// Origin에 Offset을 더해 같은 Clock 좌표계의 Deadline을 만듭니다.
    func deadline(from origin: Duration, offset: Duration) -> Duration

    /// Deadline에 도달할 때까지 취소 가능한 방식으로 대기합니다.
    func sleep(until deadline: Duration) async throws
}

extension PlaybackClock {
    func deadline(from origin: Duration, offset: Duration) -> Duration {
        origin + offset
    }
}
