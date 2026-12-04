import SwiftUI

public extension View {
    /// SwiftUI View를 PulseTarget의 Motion 값과 연결합니다.
    ///
    /// Target마다 `TimelineView`를 두고, 재생 중에는 프레임마다 재생 시간표에서 값을 계산해
    /// 투명도, 배율, 위치에 적용합니다. 재생 중이 아니면 프레임 공급을 멈추고 마지막 값을
    /// 그립니다. `.hidden` Target은 첫 body부터 투명하게 그립니다.
    ///
    /// 시스템의 동작 줄이기(Reduce Motion)가 켜져 있으면 투명도만 시간표대로 바꾸고, 배율 · 위치 ·
    /// 회전은 재생이 끝났을 때의 값으로 바로 그립니다. 동작은 `pulseReduceMotion(_:)`으로 바꿉니다.
    @MainActor
    func pulseTarget(_ target: PulseTarget) -> some View {
        modifier(PulseTargetModifier(storage: target.resolvedStorage))
    }
}

@MainActor
private struct PulseTargetModifier: ViewModifier {
    let storage: SwiftUITargetStore

    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @Environment(\.pulseReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        TimelineView(.animation(paused: !storage.isFrameDriving)) { context in
            content.motionValues(draw(at: context.date))
        }
        .sensoryFeedback(trigger: storage.hapticRequest) { _, request in
            request.haptic?.sensoryFeedback
        }
        .onAppear {
            SwiftUITargetRegistry.shared.mount(storage)
        }
        .onDisappear {
            SwiftUITargetRegistry.shared.unmount(storage)
        }
    }

    private func draw(at date: Date) -> MotionValues {
        let owner = SwiftUITargetRegistry.shared.coordinator.owner(of: storage.id)
        return storage.draw(
            owner: owner,
            at: date,
            reducingMotion: reduceMotion.reducesMotion(system: systemReducesMotion)
        )
    }
}
