import SwiftUI

public extension AnyTransition {
    /// View가 들어올 때와 나갈 때 Pulse Motion을 재생하는 Transition입니다.
    ///
    /// `if`로 View를 넣고 빼면 들어올 때 `transition`을, 나갈 때 `transition.reversed`를
    /// 재생합니다. 나갈 때는 SwiftUI가 퇴장 Motion이 끝날 때까지 View를 남겨 둡니다.
    /// Transition이 자기 재생 시간을 가지므로 `withAnimation` 없이 상태를 바꿔도 재생합니다.
    ///
    /// ```swift
    /// if isCardShown {
    ///     CardView()
    ///         .transition(.pulse(.slide))
    /// }
    /// ```
    ///
    /// - Parameter transition: 들어올 때 재생할 Transition입니다.
    @MainActor
    static func pulse(_ transition: AnimateTransition) -> AnyTransition {
        pulse(insertion: transition.motions, removal: transition.reversed.motions)
    }

    /// 들어올 때와 나갈 때 서로 다른 Pulse Motion을 재생하는 Transition입니다.
    ///
    /// ```swift
    /// .transition(.pulse(insertion: .slide, removal: .fade.reversed))
    /// ```
    @MainActor
    static func pulse(insertion: AnimateTransition, removal: AnimateTransition) -> AnyTransition {
        pulse(insertion: insertion.motions, removal: removal.motions)
    }

    /// 들어올 때 `motions`를, 나갈 때 그 역순(`reversed`)을 재생하는 Transition입니다.
    ///
    /// ```swift
    /// .transition(.pulse {
    ///     Motion(properties: [.opacity(from: 0, to: 1), .scale(from: 0.8, to: 1)], easing: .spring(.medium))
    /// })
    /// ```
    @MainActor
    static func pulse(@MotionBuilder motions: () -> [Motion]) -> AnyTransition {
        let motions = motions()
        return pulse(insertion: motions, removal: motions.reversed().map(\.reversed))
    }

    @MainActor
    private static func pulse(insertion: [Motion], removal: [Motion]) -> AnyTransition {
        let transition = PulseTransition(
            insertion: MotionTrack(motions: insertion),
            removal: MotionTrack(motions: removal)
        )
        assert(
            transition.insertion.isValid && transition.removal.isValid,
            "Pulse Transition의 Motion이 유효하지 않아요. Property가 비어 있거나 Delay가 음수이거나 재생 시간이 0 이하예요."
        )
        return AnyTransition(transition).animation(.linear(duration: transition.length))
    }
}

/// 들어올 때와 나갈 때의 Motion을 SwiftUI Transition 단계에 맞춰 그립니다.
///
/// SwiftUI가 `TransitionPhase.value`(-1 등장 전, 0 표시, 1 퇴장 후)를 `length`초 동안
/// 선형으로 움직이면, 그 위치를 시각으로 바꿔 `MotionTrack`에서 값을 꺼냅니다.
private struct PulseTransition: Transition {
    let insertion: MotionTrack
    let removal: MotionTrack

    /// 등장과 퇴장 중 긴 쪽의 정착 시간입니다. 짧은 쪽은 끝난 뒤 끝 상태를 유지합니다.
    var length: TimeInterval {
        max(insertion.settleDuration, removal.settleDuration, 0.001)
    }

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(
            PulseTransitionModifier(
                insertion: insertion,
                removal: removal,
                length: length,
                position: phase.value
            )
        )
    }
}

private struct PulseTransitionModifier: ViewModifier, Animatable {
    let insertion: MotionTrack
    let removal: MotionTrack
    let length: TimeInterval

    /// -1이면 등장 전, 0이면 표시 상태, 1이면 퇴장 후입니다.
    var position: Double

    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @Environment(\.pulseReduceMotion) private var reduceMotion

    nonisolated var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    func body(content: Content) -> some View {
        let reducing = reduceMotion.reducesMotion(system: systemReducesMotion)
        let values = if position <= 0 {
            insertion.values(at: (1 + position) * length, reducingMotion: reducing)
        } else {
            removal.values(at: position * length, reducingMotion: reducing)
        }
        // Transition의 선형 Animation은 진행도에만 씁니다. 계산한 값까지 다시 보간하면 늦게 따라갑니다.
        return content
            .motionValues(values)
            .animation(nil, value: values)
    }
}
