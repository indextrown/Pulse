import SwiftUI

public extension View {
    /// `trigger` 값이 바뀔 때마다 이 View에서 Motion을 처음부터 재생합니다.
    ///
    /// SwiftUI의 `keyframeAnimator(initialValue:trigger:)`처럼 Target을 따로 선언하지 않고
    /// View 하나에 Motion을 붙입니다. 내부에서 `PulseTarget`을 하나 만들어 `pulseTarget(_:)`으로
    /// 연결하므로, 여러 View를 한 시간표로 묶어야 하면 `@PulseTarget`과 `Timeline`을 씁니다.
    ///
    /// ```swift
    /// RoundedRectangle(cornerRadius: 16)
    ///     .pulse(trigger: replayCount) {
    ///         Motion(properties: [.scale(from: 0.9, to: 1)], easing: .spring(.basic))
    ///     }
    /// ```
    ///
    /// 화면 진입 Motion을 나타날 때 재생하고 같은 Motion을 버튼으로 다시 재생하려면
    /// `playsOnAppear: true`를 함께 넘깁니다. 같은 View에 `pulseOnAppear(_:motions:)`를 따로
    /// 붙이면 Target이 둘이 되어 값이 겹쳐 그려집니다.
    ///
    /// ```swift
    /// CardView()
    ///     .pulse(.hidden, trigger: replayCount, playsOnAppear: true) {
    ///         AnimateTransition.slide
    ///     }
    /// ```
    ///
    /// - Parameters:
    ///   - initialVisibility: 첫 재생 전 표시 방식입니다. 기본값은 `.visible`입니다.
    ///   - trigger: 값이 바뀌면 재생을 다시 시작하는 값입니다.
    ///   - playsOnAppear: `true`면 View가 나타날 때도 재생합니다. 기본값은 `false`입니다.
    ///   - motions: 선언 순서대로 재생할 Motion입니다.
    @MainActor
    func pulse<Trigger: Equatable>(
        _ initialVisibility: PulseTarget.InitialVisibility = .visible,
        trigger: Trigger,
        playsOnAppear: Bool = false,
        @MotionBuilder motions: () -> PulseContent
    ) -> some View {
        modifier(
            PulseTriggerModifier(
                initialVisibility: initialVisibility,
                trigger: trigger,
                playsOnAppear: playsOnAppear,
                content: motions()
            )
        )
    }

    /// View가 나타날 때 이 View에서 Motion을 재생합니다.
    ///
    /// 화면 진입 Motion은 `.hidden`을 넘겨 첫 body부터 투명하게 그리고, 첫 Motion에서 Opacity를
    /// `0`에서 표시 값으로 바꿉니다. `onAppear`와 같은 시점에 재생하므로, 화면에 다시 나타날
    /// 때도 처음부터 재생합니다.
    ///
    /// ```swift
    /// CardView()
    ///     .pulseOnAppear(.hidden) {
    ///         AnimateTransition.slide
    ///     }
    /// ```
    ///
    /// - Parameters:
    ///   - initialVisibility: 첫 재생 전 표시 방식입니다. 기본값은 `.visible`입니다.
    ///   - motions: 선언 순서대로 재생할 Motion입니다.
    @MainActor
    func pulseOnAppear(
        _ initialVisibility: PulseTarget.InitialVisibility = .visible,
        @MotionBuilder motions: () -> PulseContent
    ) -> some View {
        modifier(
            PulseTriggerModifier(
                initialVisibility: initialVisibility,
                trigger: 0,
                playsOnAppear: true,
                content: motions()
            )
        )
    }
}

/// View 하나에 Target을 만들어 연결하고, 나타날 때나 `trigger`가 바뀔 때 Motion을 재생합니다.
@MainActor
private struct PulseTriggerModifier<Trigger: Equatable>: ViewModifier {
    let trigger: Trigger
    let playsOnAppear: Bool
    let content: PulseContent

    @PulseTarget private var target: PulseTarget

    init(
        initialVisibility: PulseTarget.InitialVisibility,
        trigger: Trigger,
        playsOnAppear: Bool,
        content: PulseContent
    ) {
        self.trigger = trigger
        self.playsOnAppear = playsOnAppear
        self.content = content
        _target = PulseTarget(initialVisibility)
    }

    func body(content: Content) -> some View {
        content
            .pulseTarget(target)
            .onAppear {
                if playsOnAppear {
                    play()
                }
            }
            .onChange(of: trigger) {
                play()
            }
    }

    private func play() {
        Pulse(target: target, motions: content.motions, haptics: content.haptics).play()
    }
}
