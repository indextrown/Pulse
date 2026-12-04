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
}
#endif
