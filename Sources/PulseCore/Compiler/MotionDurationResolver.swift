import Foundation

/// Motion에 실제로 적용할 재생 시간을 한 경로에서 선택합니다.
package enum MotionDurationResolver {
    package static func resolve(
        _ motion: Motion,
        motionIndex: Int
    ) throws -> Duration {
        let resolvedDuration: TimeInterval

        if let duration = motion.duration {
            resolvedDuration = duration
        } else if case .spring(let spring) = motion.easing {
            resolvedDuration = spring.defaultDuration
        } else {
            throw PulseScheduleError.invalidDuration(motionIndex: motionIndex)
        }

        guard resolvedDuration.isFinite, resolvedDuration > 0 else {
            throw PulseScheduleError.invalidDuration(motionIndex: motionIndex)
        }

        return Duration(validatedTimeInterval: resolvedDuration)
    }
}
