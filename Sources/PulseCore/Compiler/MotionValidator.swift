import Foundation

/// 검증을 마친 Motion의 상대 Delay와 실제 Duration입니다.
struct ValidatedMotion {
    let delay: Duration
    let duration: Duration
}

/// Motion의 공개 오류 순서를 보존하며 Compiler 불변 조건을 검사합니다.
enum MotionValidator {
    static func validate(
        _ motion: Motion,
        motionIndex: Int
    ) throws -> ValidatedMotion {
        guard !motion.properties.isEmpty else {
            throw PulseScheduleError.emptyProperties(motionIndex: motionIndex)
        }

        var propertyKinds = Set<MotionProperty.Kind>()

        for property in motion.properties {
            guard propertyKinds.insert(property.kind).inserted else {
                throw PulseScheduleError.duplicateProperty(
                    motionIndex: motionIndex,
                    property: property.kind
                )
            }

            if let name = property.variableNames.sorted().first {
                throw PulseScheduleError.unresolvedVariable(
                    motionIndex: motionIndex,
                    property: property.kind,
                    name: name
                )
            }

            guard property.hasFiniteValues else {
                throw PulseScheduleError.invalidPropertyValue(
                    motionIndex: motionIndex,
                    property: property.kind
                )
            }
        }

        guard motion.delay.isFinite, motion.delay >= 0 else {
            throw PulseScheduleError.invalidDelay(motionIndex: motionIndex)
        }

        return try ValidatedMotion(
            delay: Duration(validatedTimeInterval: motion.delay),
            duration: MotionDurationResolver.resolve(
                motion,
                motionIndex: motionIndex
            )
        )
    }
}

private extension MotionProperty {
    var hasFiniteValues: Bool {
        fromValue.isFinite && toValue.isFinite
    }
}
