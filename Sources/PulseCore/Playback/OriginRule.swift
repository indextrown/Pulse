import Foundation

/// 재생 원점(t = 0)과 원점 이후 시간 진행을 정하는 상수입니다(원점 규칙 B).
///
/// Plan의 required Target이 모두 시작 상태로 그려진 뒤, `steadyInterval` 이하 프레임 간격이
/// `steadyCount`번 이어지는 프레임을 원점으로 잡습니다. 모두 그려진 뒤 `maxWait`가 지나면
/// 간격과 상관없이 시작합니다. 화면 종류(Push, Sheet 등)나 UIKit 상태는 보지 않습니다.
package struct OriginRule: Sendable, Equatable {
    /// 안정 프레임으로 보는 최대 간격입니다. 60Hz 간격의 1.5배라 120Hz에서도 통과합니다.
    package var steadyInterval: Duration

    /// 원점을 잡기 위해 이어져야 하는 안정 프레임 수입니다.
    package var steadyCount: Int

    /// 모든 required Target이 그려진 뒤 안정 프레임을 기다리는 최대 시간입니다.
    package var maxWait: Duration

    /// 원점 이후 한 프레임에 진행하는 최대 시간입니다. 프레임이 끊겨도 애니메이션을 건너뛰지 않습니다.
    package var maxStep: Duration

    /// 직전 프레임과 이 간격 안이면 같은 화면 갱신으로 봅니다.
    /// Target마다 TimelineView가 수백 µs씩 다른 시각을 받기 때문입니다.
    package var sameFrameWindow: Duration

    package init(
        steadyInterval: Duration = .milliseconds(25),
        steadyCount: Int = 2,
        maxWait: Duration = .milliseconds(250),
        maxStep: Duration = .seconds(1) / 30,
        sameFrameWindow: Duration = .milliseconds(2)
    ) {
        self.steadyInterval = steadyInterval
        self.steadyCount = steadyCount
        self.maxWait = maxWait
        self.maxStep = maxStep
        self.sameFrameWindow = sameFrameWindow
    }
}
