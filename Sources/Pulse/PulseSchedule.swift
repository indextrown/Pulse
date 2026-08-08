import Foundation

/// Pulse 안에서 해석된 Motion의 시간 구간입니다.
public struct ResolvedMotion: Hashable {
    /// 원본 Motion 설명입니다.
    public let motion: Motion

    /// Pulse 재생 시작점을 기준으로 한 Motion의 시작 시점입니다.
    public let startTime: TimeInterval

    /// Spring 기본 시간을 반영한 실제 재생 시간입니다.
    public let duration: TimeInterval

    /// Pulse 재생 시작점을 기준으로 한 Motion의 종료 시점입니다.
    public var endTime: TimeInterval {
        startTime + duration
    }

    init(motion: Motion, startTime: TimeInterval, duration: TimeInterval) {
        self.motion = motion
        self.startTime = startTime
        self.duration = duration
    }
}

/// 하나의 Pulse를 순차 재생하기 위해 해석한 시간표입니다.
public struct PulseSchedule: Hashable {
    /// 시간표가 적용할 대상의 식별자입니다.
    public let target: TargetID

    /// 작성 순서에 따라 해석한 Motion 목록입니다.
    public let motions: [ResolvedMotion]

    /// Pulse 시작부터 마지막 Motion 종료까지의 전체 시간입니다.
    public var totalDuration: TimeInterval {
        motions.last?.endTime ?? 0
    }

    init(target: TargetID, motions: [ResolvedMotion]) {
        self.target = target
        self.motions = motions
    }
}

/// Pulse 시간표를 만들 수 없는 Motion 설명의 이유입니다.
public enum PulseScheduleError: Error, Equatable {
    /// Property가 없는 Motion은 시간표에 포함할 수 없습니다.
    case emptyProperties(motionIndex: Int)

    /// Delay는 0 이상인 유한한 값이어야 합니다.
    case invalidDelay(motionIndex: Int)

    /// 재생 시간은 0보다 큰 유한한 값이어야 합니다.
    case invalidDuration(motionIndex: Int)

    /// 하나의 Motion에는 같은 종류의 Property를 하나만 선언할 수 있습니다.
    case duplicateProperty(motionIndex: Int, property: MotionProperty.Kind)

    /// Property의 시작값과 끝값은 유한한 값이어야 합니다.
    case invalidPropertyValue(motionIndex: Int, property: MotionProperty.Kind)
}

public extension Pulse {
    /// Pulse 안의 Motion을 순차 재생할 시간표로 해석합니다.
    ///
    /// 각 Motion의 `delay`는 이전 Motion이 끝난 뒤 적용합니다. Spring Motion은 별도
    /// `duration`이 없으면 Easing Token의 기본 재생 시간을 사용합니다.
    ///
    /// - Returns: Motion의 시작·종료 시점을 담은 시간표입니다.
    /// - Throws: Motion의 Property 또는 시간 값이 유효하지 않을 때 `PulseScheduleError`를 던집니다.
    func makeSchedule() throws -> PulseSchedule {
        var cursor: TimeInterval = 0
        var resolvedMotions: [ResolvedMotion] = []

        for (index, motion) in motions.enumerated() {
            guard !motion.properties.isEmpty else {
                throw PulseScheduleError.emptyProperties(motionIndex: index)
            }

            var propertyKinds = Set<MotionProperty.Kind>()

            for property in motion.properties {
                guard propertyKinds.insert(property.kind).inserted else {
                    throw PulseScheduleError.duplicateProperty(
                        motionIndex: index,
                        property: property.kind
                    )
                }

                guard property.hasFiniteValues else {
                    throw PulseScheduleError.invalidPropertyValue(
                        motionIndex: index,
                        property: property.kind
                    )
                }
            }

            guard motion.delay.isFinite, motion.delay >= 0 else {
                throw PulseScheduleError.invalidDelay(motionIndex: index)
            }

            let duration = resolvedDuration(for: motion)

            guard duration.isFinite, duration > 0 else {
                throw PulseScheduleError.invalidDuration(motionIndex: index)
            }

            let startTime = cursor + motion.delay
            resolvedMotions.append(
                ResolvedMotion(
                    motion: motion,
                    startTime: startTime,
                    duration: duration
                )
            )
            cursor = startTime + duration
        }

        return PulseSchedule(target: target, motions: resolvedMotions)
    }

    private func resolvedDuration(for motion: Motion) -> TimeInterval {
        if let duration = motion.duration {
            return duration
        }

        guard case .spring(let spring) = motion.easing else {
            preconditionFailure("Bezier Motion requires an explicit duration.")
        }

        return spring.defaultDuration
    }
}

private extension MotionProperty {
    var hasFiniteValues: Bool {
        switch self {
        case .opacity(let from, let to),
             .scale(let from, let to),
             .translateX(let from, let to),
             .translateY(let from, let to):
            from.isFinite && to.isFinite
        }
    }
}
