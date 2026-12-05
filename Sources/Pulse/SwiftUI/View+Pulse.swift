import SwiftUI

public extension View {
    /// `trigger` 값이 바뀔 때마다 이 View에서 Motion을 처음부터 재생합니다.
    ///
    /// SwiftUI의 `keyframeAnimator(initialValue:trigger:)`처럼 Target을 따로 선언하지 않고
    /// View 하나에 Motion을 붙입니다. 내부에서 Target을 하나 만들어 이 View에 연결합니다.
    ///
    /// ```swift
    /// RoundedRectangle(cornerRadius: 16)
    ///     .pulse(trigger: replayCount) {
    ///         Motion(properties: [.scale(from: 0.9, to: 1)], easing: .spring(.basic))
    ///     }
    /// ```
    ///
    /// `playsOnAppear: true`면 View가 나타날 때도 재생하고, 첫 body부터 첫 Motion의 시작값
    /// (예: `.slide`면 투명하고 16pt 아래)으로 그립니다.
    ///
    /// ```swift
    /// CardView()
    ///     .pulse(trigger: replayCount, playsOnAppear: true) {
    ///         AnimateTransition.slide
    ///     }
    /// ```
    ///
    /// 재생 중인지 보거나 멈춰야 하면 `target`에 직접 선언한 Target을 넘깁니다. 그 Target으로
    /// 재생하므로 밖에서 `target.isPlaying`, `target.cancel()`을 쓸 수 있습니다. 이때 시작
    /// 표시는 Target 선언(`@PulseTarget(.hidden)` 등)을 따르고, `pulseTarget(_:)`은 따로 붙이지 않습니다.
    ///
    /// - Parameters:
    ///   - initialVisibility: `playsOnAppear`가 `false`일 때 첫 재생 전 표시 방식입니다. 기본값은 `.visible`입니다.
    ///   - trigger: 값이 바뀌면 재생을 다시 시작하는 값입니다.
    ///   - playsOnAppear: `true`면 View가 나타날 때도 재생합니다. 기본값은 `false`입니다.
    ///   - target: 재생할 Target입니다. `nil`이면 내부 Target을 씁니다. 기본값은 `nil`입니다.
    ///   - motions: 선언 순서대로 재생할 Motion입니다.
    @MainActor
    func pulse<Trigger: Equatable>(
        _ initialVisibility: PulseTarget.InitialVisibility = .visible,
        trigger: Trigger,
        playsOnAppear: Bool = false,
        target: PulseTarget? = nil,
        @MotionBuilder motions: () -> PulseContent
    ) -> some View {
        let content = motions()
        return modifier(
            PulseTriggerModifier(
                initialValues: playsOnAppear ? content.startValues : initialVisibility.values,
                trigger: trigger,
                playsOnAppear: playsOnAppear,
                external: target,
                content: content
            )
        )
    }

    /// View가 나타날 때 이 View에서 Motion을 재생합니다.
    ///
    /// 첫 body부터 첫 Motion의 시작값으로 그리므로 화면 진입 Motion이 완성 상태로 먼저
    /// 보이지 않습니다. `onAppear`와 같은 시점에 재생하므로, 화면에 다시 나타날 때도 처음부터 재생합니다.
    ///
    /// ```swift
    /// CardView()
    ///     .pulseOnAppear {
    ///         AnimateTransition.slide
    ///     }
    /// ```
    ///
    /// - Parameters:
    ///   - target: 재생할 Target입니다. `nil`이면 내부 Target을 씁니다. 기본값은 `nil`입니다.
    ///   - motions: 선언 순서대로 재생할 Motion입니다.
    @MainActor
    func pulseOnAppear(
        target: PulseTarget? = nil,
        @MotionBuilder motions: () -> PulseContent
    ) -> some View {
        pulse(trigger: 0, playsOnAppear: true, target: target, motions: motions)
    }

    /// View가 나타날 때 이 View에서 Motion을 재생합니다.
    @available(*, deprecated, message: "pulseOnAppear { ... }는 첫 Motion의 시작값으로 시작해요. 표시 방식을 넘기지 않아도 돼요.")
    @MainActor
    func pulseOnAppear(
        _ initialVisibility: PulseTarget.InitialVisibility,
        @MotionBuilder motions: () -> PulseContent
    ) -> some View {
        pulseOnAppear(motions: motions)
    }
}

extension PulseContent {
    /// 첫 Motion의 시작값입니다. 나타날 때 재생하는 View의 첫 body에 그립니다.
    var startValues: MotionValues {
        MotionTrack(motions: motions).values(at: 0)
    }
}

/// View에 Target을 연결하고, 나타날 때나 `trigger`가 바뀔 때 Motion을 재생합니다.
@MainActor
private struct PulseTriggerModifier<Trigger: Equatable>: ViewModifier {
    let trigger: Trigger
    let playsOnAppear: Bool
    let external: PulseTarget?
    let content: PulseContent

    @PulseTarget private var internalTarget: PulseTarget

    init(
        initialValues: MotionValues,
        trigger: Trigger,
        playsOnAppear: Bool,
        external: PulseTarget?,
        content: PulseContent
    ) {
        self.trigger = trigger
        self.playsOnAppear = playsOnAppear
        self.external = external
        self.content = content
        _internalTarget = PulseTarget(values: initialValues)
    }

    private var target: PulseTarget {
        external ?? internalTarget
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
