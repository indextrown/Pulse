/// Playback Session이 하나의 Target에 값을 쓸 수 있음을 나타내는 소유권 값입니다.
struct TargetLease: Sendable, Hashable {
    let targetID: TargetID
    let sessionID: PlaybackSessionID
    let generation: UInt64
}
