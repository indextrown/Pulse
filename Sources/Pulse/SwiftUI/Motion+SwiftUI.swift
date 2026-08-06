//
//  Motion+SwiftUI.swift
//  Pulse
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI

public extension Motion {
    var swiftUIAnimation: Animation {
        easing.swiftUIAnimation(duration: duration)
    }
}
