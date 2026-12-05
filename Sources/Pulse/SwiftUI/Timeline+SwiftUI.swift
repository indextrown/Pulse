import SwiftUI

public extension Timeline {
    /// 마운트된 SwiftUI Target에서 Timeline을 재생합니다.
    ///
    /// 재생을 요청할 때 마운트된 Target이 모두 시작 상태로 그려지고 프레임 간격이 안정되면
    /// 하나의 공통 원점에서 재생합니다. 유효하지 않은 시간표는 디버그 환경에서 개발 오류로
    /// 보고하고, 이미 취소된 재생을 돌려줍니다.
    ///
    /// - Returns: pause · resume · seek · cancel과 진행도를 다루는 재생 핸들입니다.
    @MainActor
    @discardableResult
    func play() -> PulsePlayback {
        SwiftUITargetRegistry.shared.play(
            PlaybackDefinitionSnapshot(timeline: self),
            caller: "Timeline.play()"
        )
    }

    /// Variable 값을 넘겨 Timeline을 재생합니다. `resolving(variables).play()`와 같습니다.
    @MainActor
    @discardableResult
    func play(variables: [String: Double]) -> PulsePlayback {
        resolving(variables).play()
    }
}
