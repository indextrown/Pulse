import Foundation

/// 하나의 Playback Session을 다른 재생 요청과 구분하는 내부 식별자입니다.
struct PlaybackSessionID: Sendable, Hashable {
    let rawValue: UUID

    init(rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }
}
