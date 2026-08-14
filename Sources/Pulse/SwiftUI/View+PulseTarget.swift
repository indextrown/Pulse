import SwiftUI

public extension View {
    /// SwiftUI View를 PulseTarget의 현재 Motion 값과 연결합니다.
    ///
    /// Target은 View를 직접 참조하지 않습니다. 이 modifier가 Target 저장소를 관찰하고
    /// 값이 바뀔 때 View의 투명도, 배율, 위치를 갱신합니다. `.hidden` Target은
    /// View가 최초 숨김 상태를 반영한 뒤 대기 중인 재생을 시작합니다.
    @MainActor
    func pulseTarget(_ target: PulseTarget) -> some View {
        modifier(
            PulseTargetModifier(
                storage: target.resolvedStorage,
                requiresInitialPresentationBarrier:
                    target.requiresInitialPresentationBarrier
            )
        )
    }
}

@MainActor
private struct PulseTargetModifier: ViewModifier {
    let storage: SwiftUITargetStore
    let requiresInitialPresentationBarrier: Bool
    @State private var isInitialPresentationReady: Bool
    @State private var mountToken = TargetMountToken()

    init(
        storage: SwiftUITargetStore,
        requiresInitialPresentationBarrier: Bool
    ) {
        self.storage = storage
        self.requiresInitialPresentationBarrier =
            requiresInitialPresentationBarrier
        _isInitialPresentationReady = State(
            initialValue: !requiresInitialPresentationBarrier
        )
    }

    func body(content: Content) -> some View {
        content.motionValues(storage.values)
            .opacity(isInitialPresentationReady ? 1 : 0)
            .onAppear {
                SwiftUIPresentationGate.shared.mount(
                    store: storage,
                    token: mountToken,
                    requiresFrameBoundary: requiresInitialPresentationBarrier
                )
            }
            .onDisappear {
                SwiftUIPresentationGate.shared.unmount(
                    store: storage,
                    token: mountToken
                )
            }
            .task {
                guard requiresInitialPresentationBarrier else {
                    storage.markReadyForPlayback()
                    return
                }

                await PulseInitialPresentationBarrier.wait()

                guard !Task.isCancelled else {
                    return
                }

                var transaction = Transaction()
                transaction.disablesAnimations = true

                withTransaction(transaction) {
                    isInitialPresentationReady = true
                }

                storage.markReadyForPlayback()
            }
    }
}
