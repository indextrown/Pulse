import SwiftUI

public extension View {
    /// SwiftUI View를 PulseTarget의 현재 Motion 값과 연결합니다.
    ///
    /// Target은 View를 직접 참조하지 않습니다. 이 modifier가 Target 저장소를 관찰하고
    /// 값이 바뀔 때 View의 투명도, 배율, 위치를 갱신합니다.
    @MainActor
    func pulseTarget(_ target: PulseTarget) -> some View {
        modifier(PulseTargetModifier(storage: target.resolvedStorage))
    }
}

@MainActor
private struct PulseTargetModifier: ViewModifier {
    @ObservedObject var storage: PulseTargetStorage

    func body(content: Content) -> some View {
        content.motionValues(storage.values)
    }
}
