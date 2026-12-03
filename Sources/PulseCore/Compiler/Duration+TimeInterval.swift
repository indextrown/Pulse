import Foundation

extension Duration {
    /// 검증을 마친 공개 `TimeInterval`을 Compiler 내부 시간으로 변환합니다.
    init(validatedTimeInterval value: TimeInterval) {
        self = .seconds(value)
    }

    /// 공개 Schedule이 사용하는 `TimeInterval`로 변환합니다.
    var timeInterval: TimeInterval {
        let components = self.components
        return TimeInterval(components.seconds)
            + TimeInterval(components.attoseconds) / 1_000_000_000_000_000_000
    }
}
