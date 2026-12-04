import Foundation

/// 시각 t에서 MotionPlan의 값을 계산합니다.
///
/// 재생, 일시정지, 탐색은 모두 t를 만드는 방법만 다르고 값은 이 계산 하나로 정합니다.
extension MotionPlan {
    /// Spring 잔여 진동까지 포함해 모든 Target이 끝 상태에 도달하는 시각입니다.
    ///
    /// Bezier Segment는 끝 시각, Spring Segment는 시작 + 정착 시간을 쓰고, 그중 가장 늦은 값입니다.
    /// 항상 `duration` 이상입니다.
    var settleDuration: Duration {
        var latest = duration
        for segments in tracks.values {
            for segment in segments {
                let settle = segment.start + .seconds(segment.settleLength)
                if settle > latest {
                    latest = settle
                }
            }
        }
        return latest
    }

    /// Plan에 있는 모든 Target의 시각 `time` 값입니다.
    func sample(at time: Duration?) -> [TargetID: MotionValues] {
        var values: [TargetID: MotionValues] = [:]
        values.reserveCapacity(tracks.count)
        for targetID in tracks.keys {
            values[targetID] = sample(targetID, at: time)
        }
        return values
    }

    /// Target 하나의 시각 `time` 값입니다.
    ///
    /// - `time`이 `nil`이거나 첫 Segment 시작 전이면 첫 Segment의 시작값입니다.
    /// - 그 밖에는 시작 시각이 `time` 이하인 Segment를 시간순으로 적용하고, 같은 Property는
    ///   나중 Segment가 덮습니다. Bezier는 할당 구간 끝에서 멈추고 Spring은 정착할 때까지 계속됩니다.
    /// - 앞 Spring이 아직 정착하지 않은 Property를 다음 Segment가 이어 쓰면, 다음 Segment는
    ///   선언한 시작값 대신 그 시점의 값에서 출발합니다.
    func sample(_ targetID: TargetID, at time: Duration?) -> MotionValues {
        guard let segments = tracks[targetID], let first = segments.first else {
            return MotionValues()
        }
        guard let time, time >= first.start else {
            return MotionValues().interpolating(first.motion, progress: 0)
        }
        return Self.values(of: segments, upTo: segments.count, at: time)
    }

    private static func values(
        of segments: [Segment],
        upTo count: Int,
        at time: Duration
    ) -> MotionValues {
        var values = MotionValues()

        for index in 0..<count {
            let segment = segments[index]
            guard segment.start <= time else {
                break
            }

            var motion = segment.motion
            let continuing = unsettledKinds(before: index, in: segments, at: segment.start)
                .intersection(motion.properties.map(\.kind))
            if !continuing.isEmpty {
                let current = Self.values(of: segments, upTo: index, at: segment.start)
                motion = motion.startingFrom(current, for: continuing)
            }

            let elapsed = (time - segment.start).timeInterval
            values = values.interpolating(motion, progress: segment.progress(elapsed: elapsed))
        }

        return values
    }

    /// `index` 앞의 Spring Segment 중 `time`에 아직 정착하지 않은 것이 바꾸는 Property 종류입니다.
    private static func unsettledKinds(
        before index: Int,
        in segments: [Segment],
        at time: Duration
    ) -> Set<MotionProperty.Kind> {
        var kinds = Set<MotionProperty.Kind>()
        for earlier in segments[..<index] {
            guard case .spring = earlier.motion.easing else {
                continue
            }
            if time < earlier.start + .seconds(earlier.settleLength) {
                kinds.formUnion(earlier.motion.properties.map(\.kind))
            }
        }
        return kinds
    }
}

extension MotionPlan.Segment {
    /// 시작부터 끝 상태에 도달하기까지의 시간(초)입니다. Spring은 정착 시간, Bezier는 할당 길이입니다.
    var settleLength: Double {
        switch motion.easing {
        case .bezier:
            length.timeInterval
        case .spring(let token):
            SpringCurve(token, duration: length.timeInterval).settlingTime
        }
    }

    /// 시작 후 `elapsed`초 뒤의 Easing 진행도입니다.
    func progress(elapsed: Double) -> Double {
        let length = length.timeInterval
        switch motion.easing {
        case .bezier(let token):
            guard length > 0 else {
                return 1
            }
            return CubicBezier(token).y(atX: elapsed / length)
        case .spring(let token):
            return SpringCurve(token, duration: length).value(at: elapsed)
        }
    }
}

private extension Motion {
    /// `kinds`에 속한 Property의 시작값을 `values`의 값으로 바꾼 Motion입니다.
    func startingFrom(_ values: MotionValues, for kinds: Set<MotionProperty.Kind>) -> Motion {
        let properties = properties.map { property -> MotionProperty in
            guard kinds.contains(property.kind) else {
                return property
            }
            let current = values.value(of: property.kind)
            switch property {
            case .opacity(_, let to):
                return .opacity(from: current, to: to)
            case .scale(_, let to):
                return .scale(from: current, to: to)
            case .translateX(_, let to):
                return .translateX(from: current, to: to)
            case .translateY(_, let to):
                return .translateY(from: current, to: to)
            case .rotation(_, let to):
                return .rotation(from: current, to: to)
            }
        }
        return Motion(properties: properties, easing: easing, duration: duration, delay: delay)
    }
}
