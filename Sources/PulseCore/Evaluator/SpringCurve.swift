import Foundation

/// 0에서 1로 가는 감쇠 Spring의 해석해입니다.
///
/// SwiftUI `Spring(duration:bounce:)`과 같은 매개변수화를 씁니다. 질량은 1, 고유 진동수는
/// ω₀ = 2π / duration, 감쇠비는 ζ = 1 − bounce이고 시작 속도는 0입니다.
package struct SpringCurve: Sendable, Hashable {
    /// 정착으로 보는 끝값과의 차이입니다. SwiftUI `Spring.settlingDuration`과 같은 값입니다.
    package static let settlingEpsilon = 0.001

    package let duration: Double
    package let bounce: Double

    /// 끝값과의 차이가 계속 `settlingEpsilon` 아래에 머무는 첫 시각(초)입니다.
    package let settlingTime: Double

    private let naturalFrequency: Double
    private let dampingRatio: Double

    /// - Parameters:
    ///   - duration: Spring의 지각 재생 시간(초)입니다. 0보다 커야 합니다.
    ///   - bounce: 반동 크기입니다. 0...1로 자릅니다. 0이면 임계 감쇠입니다.
    package init(duration: Double, bounce: Double) {
        let bounce = min(max(bounce, 0), 1)
        let naturalFrequency = 2 * Double.pi / duration
        let dampingRatio = 1 - bounce

        self.duration = duration
        self.bounce = bounce
        self.naturalFrequency = naturalFrequency
        self.dampingRatio = dampingRatio
        self.settlingTime = Self.settlingTime(
            naturalFrequency: naturalFrequency,
            dampingRatio: dampingRatio
        )
    }

    /// Easing Token의 반동으로 곡선을 만듭니다.
    package init(_ token: Easing.Spring, duration: Double) {
        self.init(duration: duration, bounce: token.bounce)
    }

    /// 시작 후 `time`초 뒤의 진행도입니다. 정착 시간 이후에는 정확히 1입니다.
    package func value(at time: Double) -> Double {
        if time <= 0 {
            return 0
        }
        // Duration과 초 사이를 오가며 생기는 1ns 미만의 오차로 정착 직후를 놓치지 않게 합니다.
        if time >= settlingTime - 1e-9 {
            return 1
        }
        return 1 - Self.displacement(
            at: time,
            naturalFrequency: naturalFrequency,
            dampingRatio: dampingRatio
        )
    }

    /// 끝값까지 남은 거리 1 − x(t)입니다.
    private static func displacement(
        at time: Double,
        naturalFrequency omega: Double,
        dampingRatio zeta: Double
    ) -> Double {
        if zeta >= 1 {
            return exp(-omega * time) * (1 + omega * time)
        }
        let dampedFrequency = omega * (1 - zeta * zeta).squareRoot()
        let decay = exp(-zeta * omega * time)
        return decay * (
            cos(dampedFrequency * time)
                + (zeta * omega / dampedFrequency) * sin(dampedFrequency * time)
        )
    }

    private static func settlingTime(naturalFrequency omega: Double, dampingRatio zeta: Double) -> Double {
        if zeta >= 1 {
            // 임계 감쇠는 단조 감소하므로 처음 기준 아래로 내려간 시각이 정착 시각입니다.
            var time = 0.0
            while displacement(at: time, naturalFrequency: omega, dampingRatio: zeta) >= settlingEpsilon {
                time += 0.001
            }
            return time
        }
        // 감쇠 포락선 e^(−ζω₀t) · √(1 + (ζω₀/ωd)²)가 기준 아래로 내려가는 시각입니다.
        let dampedFrequency = omega * (1 - zeta * zeta).squareRoot()
        let amplitude = (1 + pow(zeta * omega / dampedFrequency, 2)).squareRoot()
        return log(amplitude / settlingEpsilon) / (zeta * omega)
    }
}
