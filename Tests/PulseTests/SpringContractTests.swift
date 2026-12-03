import SwiftUI
import Testing
@testable import Pulse
import PulseCore

/// PulseCore의 Spring 해석해가 SwiftUI `Spring(duration:bounce:)`과 같은 곡선인지 대조합니다.
struct SpringContractTests {
    @Test("Spring 토큰은 SwiftUI Spring과 1ms 간격에서 1e-3 안으로 일치한다", arguments: Easing.Spring.allCases)
    func springMatchesSwiftUI(_ token: Easing.Spring) {
        let duration = token.defaultDuration
        let curve = SpringCurve(token, duration: duration)
        let reference = SwiftUI.Spring(duration: duration, bounce: token.bounce)
        let end = max(reference.settlingDuration, curve.settlingTime)

        var time = 0.0
        while time <= end {
            let expected = reference.value(target: 1.0, initialVelocity: 0, time: time)
            #expect(abs(curve.value(at: time) - expected) <= 1e-3, "token \(token), t \(time)")
            time += 0.001
        }
    }

    /// SwiftUI `settlingDuration`은 실제 곡선보다 넉넉한 추정값이라(D-9) 길이를 맞추지 않고,
    /// 정착 시간 뒤로 SwiftUI 곡선이 실제로 끝값 근처에 머무는지를 봅니다.
    @Test("Spring 정착 시간 뒤로는 SwiftUI 곡선이 끝값과 0.001 안에 머물고, settlingDuration보다 늦지 않다", arguments: Easing.Spring.allCases)
    func springSettlingTimeMatchesSwiftUICurve(_ token: Easing.Spring) {
        let duration = token.defaultDuration
        let curve = SpringCurve(token, duration: duration)
        let reference = SwiftUI.Spring(duration: duration, bounce: token.bounce)

        #expect(curve.settlingTime <= reference.settlingDuration, "token \(token), ours \(curve.settlingTime), swiftUI \(reference.settlingDuration)")

        var time = curve.settlingTime
        while time <= curve.settlingTime + 1 {
            let value = reference.value(target: 1.0, initialVelocity: 0, time: time)
            #expect(abs(1 - value) < SpringCurve.settlingEpsilon, "token \(token), t \(time)")
            time += 0.001
        }
    }

    @Test("SwiftUI Animation 변환은 Core Easing의 수치를 쓴다")
    func swiftUIAnimationUsesCoreValues() {
        #expect(Easing.bezier(.ease).swiftUIAnimation(duration: 0.3) == .timingCurve(0.42, 0, 0.58, 1, duration: 0.3))
        #expect(Easing.bezier(.out).swiftUIAnimation(duration: 0.3) == .timingCurve(0, 0, 0.58, 1, duration: 0.3))
        #expect(Easing.bezier(.expo).swiftUIAnimation(duration: 0.3) == .timingCurve(0.16, 1, 0.3, 1, duration: 0.3))
        #expect(Easing.bezier(.back).swiftUIAnimation(duration: 0.3) == .timingCurve(0.34, 1.56, 0.64, 1, duration: 0.3))
        #expect(Easing.spring(.medium).swiftUIAnimation() == .spring(duration: 0.35, bounce: 0.12))
        #expect(Easing.spring(.large).swiftUIAnimation() == .spring(duration: 0.55, bounce: 0.18))
        #expect(Easing.spring(.quick).swiftUIAnimation() == .spring(duration: 0.25, bounce: 0))
    }
}
