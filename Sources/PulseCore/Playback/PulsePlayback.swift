import Foundation

/// 재생 하나의 상태와 시간입니다. `play()`가 돌려주는 공개 핸들이기도 합니다.
///
/// 시간은 플랫폼 Adapter가 넘기는 프레임 시각 하나만 씁니다. 원점은 원점 규칙 B로 정하고,
/// 그 뒤로는 프레임 간격을 `OriginRule.maxStep`으로 잘라 더합니다. 값은 `MotionPlan.sample`로
/// 계산하므로 pause · seek · progress는 시간을 다루는 방법만 다릅니다.
@MainActor
public final class PulsePlayback {
    /// 재생 상태입니다.
    public enum State: Sendable, Hashable {
        /// 원점을 기다리는 중입니다. 첫 Motion의 시작값을 그립니다.
        case armed

        /// 원점 이후 프레임마다 시간이 흐릅니다.
        case running

        /// 멈춘 상태입니다. 프레임 공급이 꺼지고 멈춘 시간은 더하지 않습니다.
        case paused

        /// Spring 잔여 진동까지 끝났습니다. 끝값을 그립니다.
        case finished

        /// 취소됐습니다. 마지막으로 그린 값을 유지합니다.
        case cancelled
    }

    /// 지금 재생 상태입니다.
    public private(set) var state: State = .armed {
        didSet {
            if state != oldValue {
                onStateChange?(state)
                if isCompleted {
                    deliverCompletion()
                }
            }
        }
    }

    /// 재생이 끝났는지입니다. finished와 cancelled에서 참입니다.
    public var isCompleted: Bool {
        state == .finished || state == .cancelled
    }

    /// 재생이 끝나면(finished 또는 cancelled) `handler`를 부릅니다.
    ///
    /// 상태가 바뀐 뒤 다음 런루프에서 부르므로, `handler` 안에서 SwiftUI 상태를 바꿔도 됩니다.
    /// 이미 끝난 재생이면 다음 런루프에서 바로 부릅니다. 여러 번 등록하면 등록한 순서대로 부릅니다.
    ///
    /// ```swift
    /// Pulse(target: cardTarget) { AnimateTransition.slide.reversed }
    ///     .play()
    ///     .onCompletion { state in
    ///         if state == .finished { isCardShown = false }
    ///     }
    /// ```
    ///
    /// - Parameter handler: 끝난 상태(`.finished` 또는 `.cancelled`)를 받습니다.
    /// - Returns: 이어서 쓸 수 있도록 이 재생을 돌려줍니다.
    @discardableResult
    public func onCompletion(_ handler: @escaping @MainActor (State) -> Void) -> PulsePlayback {
        completionHandlers.append(handler)
        if isCompleted {
            deliverCompletion()
        }
        return self
    }

    /// 재생이 끝날 때까지 기다렸다가 끝난 상태(`.finished` 또는 `.cancelled`)를 돌려줍니다.
    ///
    /// ```swift
    /// let state = await Timeline { ... }.play().completion
    /// ```
    public var completion: State {
        get async {
            await withCheckedContinuation { continuation in
                onCompletion { state in
                    continuation.resume(returning: state)
                }
            }
        }
    }

    /// Plan 길이 대비 진행도입니다. 0...1이며 Spring 잔여 진동 구간에서도 1을 넘지 않습니다.
    ///
    /// 원점 전에 `seek(to:)`를 불렀다면 원점에서 적용할 위치를 돌려줍니다. 무한 반복이면 지금 주기
    /// 안의 진행도입니다.
    public var progress: Double {
        let duration = plan.duration
        guard duration > .zero else {
            return state == .finished ? 1 : 0
        }
        let position = hasOrigin ? looped(elapsed) : (pendingSeek ?? .zero)
        return min(max(position / duration, 0), 1)
    }

    /// 재생할 시간표입니다.
    let plan: MotionPlan

    /// 원점 규칙 상수입니다.
    let rule: OriginRule

    /// 이 재생이 값을 그리는 Target입니다. Target을 놓으면 빠지고, 모두 빠지면 cancelled가 됩니다.
    package private(set) var targets: Set<TargetID>

    /// 원점을 잡기 위해 그려져야 하는 Target입니다. 재생을 시작할 때 마운트된 Target입니다.
    package private(set) var required: Set<TargetID>

    /// 원점 이후 흐른 시간입니다. 원점 전에는 `.zero`입니다.
    private(set) var elapsed: Duration = .zero

    /// Adapter가 프레임을 공급해야 하는지입니다. armed와 running에서만 참입니다.
    package var isFrameDriving: Bool {
        state == .armed || state == .running
    }

    /// 상태가 바뀔 때 부릅니다. SwiftUI Adapter는 body 밖으로 미뤄 관찰 값을 갱신합니다.
    package var onStateChange: ((State) -> Void)?

    /// 재생 시각이 Haptic 자리를 지날 때 부릅니다. 프레임 처리 중에 불리므로 Adapter가 body 밖으로 미룹니다.
    ///
    /// 이 재생이 아직 그리는 Target의 Haptic만 부릅니다. `seek(to:)`으로 건너뛴 Haptic은 부르지 않습니다.
    package var onHaptic: ((Haptic, TargetID) -> Void)?

    private var hasOrigin = false
    private var pendingSeek: Duration?
    private var presented: Set<TargetID> = []
    private var allPresentedAt: Duration?
    private var steadyFrames = 0
    private var lastFrame: Duration?
    private var stateBeforePause: State = .armed
    private var settledValuesCache: [TargetID: MotionValues] = [:]
    private var completionHandlers: [@MainActor (State) -> Void] = []

    package init(plan: MotionPlan, required: Set<TargetID>, rule: OriginRule = OriginRule()) {
        self.plan = plan
        self.rule = rule
        self.targets = plan.targetIDs
        self.required = required.intersection(plan.targetIDs)
    }

    // MARK: - Public controls

    /// 재생을 멈춥니다. armed와 running에서만 동작합니다.
    public func pause() {
        guard isFrameDriving else {
            return
        }
        stateBeforePause = state
        lastFrame = nil
        state = .paused
    }

    /// 멈춘 곳에서 다시 재생합니다. 다시 시작한 뒤 첫 프레임은 시간을 더하지 않습니다.
    public func resume() {
        guard state == .paused else {
            return
        }
        lastFrame = nil
        if stateBeforePause == .armed {
            allPresentedAt = nil
            steadyFrames = 0
        }
        state = stateBeforePause
    }

    /// 진행도 `progress`(0...1로 자름) 위치로 옮깁니다.
    ///
    /// 원점 전이면 보관했다가 원점에서 적용합니다. finished와 cancelled에서는 무시합니다.
    public func seek(to progress: Double) {
        guard state != .finished, state != .cancelled else {
            return
        }
        let position = plan.duration * min(max(progress, 0), 1)
        if hasOrigin {
            elapsed = position
        } else {
            pendingSeek = position
        }
    }

    /// 재생을 취소합니다. 마지막으로 그린 값을 유지합니다.
    public func cancel() {
        guard state != .finished, state != .cancelled else {
            return
        }
        lastFrame = nil
        state = .cancelled
    }

    // MARK: - Adapter SPI

    /// Target의 프레임 시각 `timestamp`에서 그릴 값입니다. 프레임을 처리한 뒤 샘플링합니다.
    ///
    /// `reducingMotion`이 참이면 투명도만 시간표대로 바꾸고, 배율 · 위치 같은 움직임은
    /// 재생이 끝났을 때의 값으로 고정합니다(동작 줄이기).
    package func values(
        for target: TargetID,
        frame timestamp: Duration,
        reducingMotion: Bool = false
    ) -> MotionValues {
        let time = frame(target: target, timestamp: timestamp)
        let values = plan.sample(target, at: time)
        guard reducingMotion else {
            return values
        }
        return values.replacingMovement(with: settledValues(for: target))
    }

    /// 이 재생에 Target의 Motion이 있는지입니다. 없으면(Haptic만 있는 Target) 값을 그리지 않고 지금 값을 둡니다.
    package func hasMotion(for target: TargetID) -> Bool {
        plan.tracks[target] != nil
    }

    /// Target이 재생을 마쳤을 때의 값입니다. 동작 줄이기에서 움직임 값으로 씁니다.
    private func settledValues(for target: TargetID) -> MotionValues {
        if let cached = settledValuesCache[target] {
            return cached
        }
        let values = plan.sample(target, at: plan.settleDuration)
        settledValuesCache[target] = values
        return values
    }

    /// Target 하나가 그려진 프레임을 처리하고 샘플링할 시각을 돌려줍니다. 원점 전에는 `nil`입니다.
    ///
    /// 같은 화면 갱신에서 Target마다 조금씩 다른 시각이 오므로 `sameFrameWindow` 안의 시각은
    /// 한 프레임으로 묶습니다.
    func frame(target: TargetID, timestamp: Duration) -> Duration? {
        guard isFrameDriving, targets.contains(target) else {
            return hasOrigin ? looped(elapsed) : nil
        }

        let delta = lastFrame.map { timestamp - $0 }
        let isNewFrame = delta.map { $0 > rule.sameFrameWindow } ?? true
        if isNewFrame {
            lastFrame = timestamp
        }

        if state == .running {
            if isNewFrame, let delta {
                let before = looped(elapsed)
                elapsed += min(delta, rule.maxStep)
                finishIfSettled()
                fireHaptics(after: before, through: looped(elapsed))
            } else {
                finishIfSettled()
            }
            return looped(elapsed)
        }

        presented.insert(target)
        return detectOrigin(at: timestamp, isNewFrame: isNewFrame, delta: delta)
    }

    /// Target을 이 재생에서 뺍니다. 언마운트되거나 새 재생이 슬롯을 가져갈 때 부릅니다.
    ///
    /// 원점 전이면 required에서도 빠져 남은 Target만으로 원점을 잡습니다.
    func release(_ target: TargetID) {
        targets.remove(target)
        required.remove(target)
        presented.remove(target)
        if targets.isEmpty {
            cancel()
        }
    }

    // MARK: - Private

    private func detectOrigin(at timestamp: Duration, isNewFrame: Bool, delta: Duration?) -> Duration? {
        guard presented.isSuperset(of: required) else {
            return nil
        }
        guard let allPresentedAt else {
            allPresentedAt = timestamp
            return nil
        }
        guard isNewFrame, timestamp > allPresentedAt else {
            return nil
        }

        let isSteady = delta.map { $0 <= rule.steadyInterval } ?? false
        steadyFrames = isSteady ? steadyFrames + 1 : 0
        let waitedTooLong = timestamp - allPresentedAt >= rule.maxWait
        guard steadyFrames >= rule.steadyCount || waitedTooLong else {
            return nil
        }

        hasOrigin = true
        elapsed = pendingSeek ?? .zero
        pendingSeek = nil
        state = .running
        finishIfSettled()
        fireHaptics(from: looped(elapsed), through: looped(elapsed))
        return looped(elapsed)
    }

    /// `start` 초과 `end` 이하 시각의 Haptic을 부릅니다. 무한 반복에서 주기를 넘으면 두 구간으로 나눕니다.
    private func fireHaptics(after start: Duration, through end: Duration) {
        guard onHaptic != nil, !plan.hapticEvents.isEmpty else {
            return
        }
        if end >= start {
            fire { $0 > start && $0 <= end }
        } else {
            fire { $0 > start && $0 <= plan.duration }
            fire { $0 >= .zero && $0 <= end }
        }
    }

    /// `start` 이상 `end` 이하 시각의 Haptic을 부릅니다. 원점에서 첫 자리의 Haptic을 부를 때 씁니다.
    private func fireHaptics(from start: Duration, through end: Duration) {
        guard onHaptic != nil, !plan.hapticEvents.isEmpty else {
            return
        }
        fire { $0 >= start && $0 <= end }
    }

    private func fire(where isInRange: (Duration) -> Bool) {
        for event in plan.hapticEvents where isInRange(event.time) && targets.contains(event.target) {
            onHaptic?(event.haptic, event.target)
        }
    }

    /// 무한 반복이면 `time`을 한 주기 안의 시각으로 돌립니다. 아니면 그대로입니다.
    private func looped(_ time: Duration) -> Duration {
        let cycle = plan.duration
        guard plan.repeatsForever, cycle > .zero, time >= cycle else {
            return time
        }
        let completedCycles = Int(time / cycle)
        return time - cycle * completedCycles
    }

    /// 등록된 완료 핸들러를 다음 런루프에서 부르고 비웁니다.
    private func deliverCompletion() {
        guard !completionHandlers.isEmpty else {
            return
        }
        let handlers = completionHandlers
        completionHandlers = []
        let state = state
        Task { @MainActor in
            for handler in handlers {
                handler(state)
            }
        }
    }

    private func finishIfSettled() {
        guard !plan.repeatsForever else {
            return
        }
        let settle = plan.settleDuration
        guard elapsed >= settle else {
            return
        }
        elapsed = settle
        state = .finished
    }
}
