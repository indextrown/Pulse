import Foundation

/// 하나의 Motion 선언을 절대 시간 Offset으로 해석한 불변 값입니다.
struct CompiledMotion: Hashable {
    let targetID: TargetID
    let declarationIndex: Int
    let motionIndex: Int
    let startOffset: Duration
    let duration: Duration
    let endOffset: Duration
    let motion: Motion
}

/// 하나의 Target에서 시간순으로 실행할 Motion 목록입니다.
struct CompiledTargetTrack: Equatable {
    let targetID: TargetID
    let motions: [CompiledMotion]
    let firstMotion: CompiledMotion
    let endOffset: Duration
}

/// 같은 절대 Offset에서 함께 시작할 Motion 묶음입니다.
struct PlaybackStartBatch: Equatable {
    let offset: Duration
    let motions: [CompiledMotion]
}

/// Scheduler가 추가 시간 계산 없이 읽을 수 있는 불변 실행 계획입니다.
///
/// Plan은 Target 객체, Task, Clock과 플랫폼 Renderer를 보관하지 않습니다.
struct CompiledPlaybackPlan: Equatable {
    let tracks: [TargetID: CompiledTargetTrack]
    let startBatches: [PlaybackStartBatch]
    let targetIDs: Set<TargetID>
    let totalDuration: Duration
}

extension Duration {
    /// 검증을 마친 공개 `TimeInterval`을 Compiler 내부 시간으로 변환합니다.
    init(validatedTimeInterval value: TimeInterval) {
        self = .seconds(value)
    }

    /// 기존 Schedule Facade가 사용하는 `TimeInterval`로 변환합니다.
    var timeInterval: TimeInterval {
        let components = self.components
        return TimeInterval(components.seconds)
            + TimeInterval(components.attoseconds) / 1_000_000_000_000_000_000
    }
}
