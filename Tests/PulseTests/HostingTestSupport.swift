import Foundation

#if os(macOS)
import AppKit

extension NSView {
    /// SwiftUI가 상태 변화로 예약한 갱신을 처리하도록 레이아웃과 런루프를 한 번씩 돌립니다.
    ///
    /// 창이 없는 호스트에서는 macOS 버전에 따라 관찰 값 변화가 `layoutSubtreeIfNeeded()` 한 번에
    /// 반영되지 않습니다(macOS 15 CI에서 확인). 런루프를 잠깐 돌려 예약된 갱신을 처리합니다.
    @MainActor
    func settleSwiftUI() {
        layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        layoutSubtreeIfNeeded()
    }

    /// `condition`이 참이 될 때까지 최대 `timeout`초 동안 레이아웃과 런루프를 돌립니다.
    ///
    /// CI 호스트처럼 갱신이 늦게 처리되는 환경에서 결과를 기다릴 때 씁니다. 조건이 끝내 거짓이면
    /// 그대로 돌아오고, 테스트의 `#expect`가 실패를 보고합니다.
    @MainActor
    func settleSwiftUI(timeout: TimeInterval = 2, until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        settleSwiftUI()
        while !condition(), Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            layoutSubtreeIfNeeded()
        }
    }
}
#endif
