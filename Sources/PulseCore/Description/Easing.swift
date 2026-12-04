//
//  Easing.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import Foundation

/// 값이 시작점에서 끝점까지 변하는 속도를 정하는 규칙입니다.
///
/// Bezier는 정해진 시간 안의 가속과 감속을 표현합니다. Spring은 반동과 정착 시간을
/// 함께 표현합니다.
public enum Easing: Sendable, Hashable {
    /// 정해진 재생 시간 안에서 속도 변화를 조절하는 Bezier Easing입니다.
    case bezier(Bezier)

    /// 반동과 정착 시간을 사용하는 Spring Easing입니다.
    case spring(Spring)

    /// Bezier 곡선의 움직임을 의미로 구분한 Token입니다.
    public enum Bezier: String, CaseIterable, Sendable, Hashable {
        /// 자연스럽게 가속한 뒤 감속합니다.
        case ease

        /// 빠르게 출발하고 부드럽게 멈춥니다.
        case out

        /// 초반에 빠르게 이동하고 긴 감속으로 멈춥니다.
        case expo

        /// 끝값을 살짝 지난 뒤 되돌아옵니다.
        case back

        /// CSS `cubic-bezier`와 같은 의미의 두 제어점입니다. 시작점은 (0, 0), 끝점은 (1, 1)입니다.
        package var controlPoints: (x1: Double, y1: Double, x2: Double, y2: Double) {
            switch self {
            case .ease:
                (0.42, 0, 0.58, 1)
            case .out:
                (0, 0, 0.58, 1)
            case .expo:
                (0.16, 1, 0.3, 1)
            case .back:
                (0.34, 1.56, 0.64, 1)
            }
        }
    }

    /// Spring의 반응 속도와 반동을 의미로 구분한 Token입니다.
    public enum Spring: String, CaseIterable, Sendable, Hashable {
        /// 가장 짧은 시간 안에 반동 없이 반응합니다.
        case quick

        /// 일반적인 상태 변화에 반동 없이 반응합니다.
        case basic

        /// 작은 변화에 빠르게 반응합니다.
        case small

        /// 빠르게 움직이며 약한 반동을 더합니다.
        case medium

        /// 큰 움직임에 분명한 반동을 더합니다.
        case large

        /// 반동 없이 천천히 끝값에 도달합니다.
        case slow

        /// Token이 별도 Duration 없이 사용될 때 적용하는 기본 재생 시간입니다.
        public var defaultDuration: TimeInterval {
            switch self {
            case .quick:
                0.25
            case .basic:
                0.50
            case .small:
                0.38
            case .medium:
                0.35
            case .large:
                0.55
            case .slow:
                1.10
            }
        }

        /// SwiftUI `Spring(duration:bounce:)`과 같은 의미의 반동 크기입니다. `0`이면 반동이 없습니다.
        package var bounce: Double {
            switch self {
            case .quick, .basic, .small, .slow:
                0
            case .medium:
                0.12
            case .large:
                0.18
            }
        }
    }
}
