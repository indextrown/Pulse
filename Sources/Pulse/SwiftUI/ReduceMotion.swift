import SwiftUI

/// 동작 줄이기(Reduce Motion)에서 Pulse가 움직임을 줄이는 방식입니다.
///
/// 움직임을 줄이면 투명도만 시간표대로 바꾸고, 배율 · 위치 · 회전은 재생이 끝났을 때의 값으로
/// 바로 그립니다. 등장 Motion은 제자리에서 서서히 나타나고, 강조 Effect는 움직이지 않습니다.
public enum PulseReduceMotion: Sendable, Hashable {
    /// 시스템 설정(`accessibilityReduceMotion`)을 따릅니다. 기본값입니다.
    case automatic

    /// 시스템 설정과 상관없이 늘 움직임을 줄입니다.
    case always

    /// 시스템 설정과 상관없이 움직임을 줄이지 않습니다. 움직임 자체가 정보를 전달할 때만 씁니다.
    case never

    func reducesMotion(system: Bool) -> Bool {
        switch self {
        case .automatic:
            system
        case .always:
            true
        case .never:
            false
        }
    }
}

public extension EnvironmentValues {
    /// 하위 View의 `pulseTarget(_:)`이 동작 줄이기를 다루는 방식입니다. 기본값은 `.automatic`입니다.
    @Entry var pulseReduceMotion: PulseReduceMotion = .automatic
}

public extension View {
    /// 하위 View의 Pulse 재생이 동작 줄이기를 다루는 방식을 정합니다.
    ///
    /// ```swift
    /// ContentView()
    ///     .pulseReduceMotion(.always)
    /// ```
    func pulseReduceMotion(_ behavior: PulseReduceMotion) -> some View {
        environment(\.pulseReduceMotion, behavior)
    }
}
