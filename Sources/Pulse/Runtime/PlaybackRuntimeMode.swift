import Foundation

/// Pulse 재생 요청을 처리할 내부 Runtime을 구분합니다.
///
/// 공개 DSL에는 이 값이 저장되지 않습니다. WBS-07 성능과 시각 회귀 검증을 통과하기
/// 전까지 기본 실행 경로는 `legacy`입니다.
enum PlaybackRuntimeMode: Sendable, Equatable {
    case legacy
    case runtimeV2
}

/// 선택한 Runtime이 아직 재생 요청을 처리할 수 없을 때 발생하는 내부 오류입니다.
enum PlaybackRuntimeSelectionError: Error, Equatable {
    case unavailable(PlaybackRuntimeMode)
}

/// 한 재생 요청에서 사용할 Runtime을 선택하는 내부 진입점입니다.
///
/// 선택 상태는 Task 범위에만 적용됩니다. 테스트가 `runtimeV2`를 선택해도 범위를
/// 벗어나면 자동으로 `legacy`로 돌아가므로 다른 재생 요청에 상태가 남지 않습니다.
enum PlaybackRuntimeSelector {
    @TaskLocal private static var overriddenMode: PlaybackRuntimeMode?

    /// 현재 Task의 명시적 선택을 우선하고, 없으면 Process 구성을 사용합니다.
    static var mode: PlaybackRuntimeMode {
        overriddenMode ?? processMode
    }

    /// 현재 선택한 Runtime의 동작만 실행합니다.
    static func run<Result>(
        legacy: () throws -> Result,
        runtimeV2: () throws -> Result
    ) rethrows -> Result {
        switch mode {
        case .legacy:
            try legacy()
        case .runtimeV2:
            try runtimeV2()
        }
    }

    /// 하나의 동기 작업 범위에서 Runtime 선택을 임시로 바꿉니다.
    static func withMode<Result>(
        _ mode: PlaybackRuntimeMode,
        operation: () throws -> Result
    ) rethrows -> Result {
        try $overriddenMode.withValue(mode, operation: operation)
    }

    private static var processMode: PlaybackRuntimeMode {
        let processInfo = ProcessInfo.processInfo

        if processInfo.arguments.contains("-PulseRuntimeV2")
            || processInfo.environment["PULSE_RUNTIME"] == "v2" {
            return .runtimeV2
        }

        return .legacy
    }
}
