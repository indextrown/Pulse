import Foundation

/// CSS `cubic-bezier`와 같은 방식으로 시간 진행도 x에서 값 진행도 y를 구합니다.
///
/// 곡선은 매개변수 s에 대해 (x(s), y(s))로 정의됩니다. x에서 s를 Newton 방법으로 8회까지
/// 찾고, 수렴하지 않으면 이분법으로 1e-6까지 좁힌 뒤 y(s)를 돌려줍니다.
package struct CubicBezier: Sendable, Hashable {
    package let x1: Double
    package let y1: Double
    package let x2: Double
    package let y2: Double

    package init(x1: Double, y1: Double, x2: Double, y2: Double) {
        self.x1 = x1
        self.y1 = y1
        self.x2 = x2
        self.y2 = y2
    }

    /// Easing Token의 제어점으로 곡선을 만듭니다.
    package init(_ token: Easing.Bezier) {
        let points = token.controlPoints
        self.init(x1: points.x1, y1: points.y1, x2: points.x2, y2: points.y2)
    }

    /// 시간 진행도 `x`(0...1 밖은 끝점으로 자름)에서의 값 진행도입니다.
    package func y(atX x: Double) -> Double {
        if x <= 0 {
            return 0
        }
        if x >= 1 {
            return 1
        }
        return Self.coordinate(parameter(forX: x), y1, y2)
    }

    private func parameter(forX x: Double) -> Double {
        var s = x
        for _ in 0..<8 {
            let error = Self.coordinate(s, x1, x2) - x
            if abs(error) < 1e-7 {
                return s
            }
            let slope = Self.derivative(s, x1, x2)
            if abs(slope) < 1e-6 {
                break
            }
            s -= error / slope
        }

        // Newton이 수렴하지 않거나 범위를 벗어나면 x(s)가 단조 증가하는 [0, 1]에서 이분법을 씁니다.
        var low = 0.0
        var high = 1.0
        s = x
        while high - low > 1e-6 {
            if Self.coordinate(s, x1, x2) < x {
                low = s
            } else {
                high = s
            }
            s = (low + high) / 2
        }
        return s
    }

    /// 제어점 p1, p2를 가진 3차 Bezier 좌표입니다. 끝점은 0과 1입니다.
    private static func coordinate(_ s: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - s
        return 3 * u * u * s * p1 + 3 * u * s * s * p2 + s * s * s
    }

    private static func derivative(_ s: Double, _ p1: Double, _ p2: Double) -> Double {
        let u = 1 - s
        return 3 * u * u * p1 + 6 * u * s * (p2 - p1) + 3 * s * s * (1 - p2)
    }
}
