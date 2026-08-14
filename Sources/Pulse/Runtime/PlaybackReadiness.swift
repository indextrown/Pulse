/// 여러 Target의 준비 완료를 중복 없이 집계합니다.
///
/// 준비 신호 하나는 평균 O(1)에 처리하며, 모든 Target 집합을 신호마다 다시 비교하지
/// 않습니다. Presentation Gate가 Session 대기 상태를 관리할 때 사용하는 값 타입입니다.
struct PlaybackReadiness<Target: Hashable> {
    private(set) var remainingTargets: Set<Target>

    init(targets: Set<Target>) {
        remainingTargets = targets
    }

    var remainingTargetCount: Int {
        remainingTargets.count
    }

    var isReady: Bool {
        remainingTargets.isEmpty
    }

    /// 처음 전달된 준비 신호만 반영하고 전체 준비 여부를 반환합니다.
    @discardableResult
    mutating func markReady(_ target: Target) -> Bool {
        remainingTargets.remove(target)
        return remainingTargets.isEmpty
    }
}
