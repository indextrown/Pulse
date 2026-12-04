import SwiftUI

extension Haptic {
    /// SwiftUI `sensoryFeedback`에 넘길 피드백입니다.
    var sensoryFeedback: SensoryFeedback {
        switch self {
        case .selection:
            .selection
        case .success:
            .success
        case .warning:
            .warning
        case .error:
            .error
        case .impact(.light):
            .impact(weight: .light)
        case .impact(.medium):
            .impact(weight: .medium)
        case .impact(.heavy):
            .impact(weight: .heavy)
        }
    }
}
