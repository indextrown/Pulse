//
//  Easing.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import Foundation

public enum Easing: Hashable {
    case bezier(Bezier)
    case spring(Spring)
    
    public enum Bezier: String, CaseIterable, Hashable {
        case ease
        case out
        case expo
        case back
    }
    
    public enum Spring: String, CaseIterable, Hashable {
        case quick
        case basic
        case small
        case medium
        case large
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
    }
}
