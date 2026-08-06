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
        case medium
        case large
        case slow
    }
}
