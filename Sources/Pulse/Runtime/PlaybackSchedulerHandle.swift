/// Playback Scheduler의 실행 상태입니다.
enum PlaybackSchedulerState: Equatable {
    case scheduled
    case running
    case finished
    case cancelled
    case failed

    var isTerminal: Bool {
        switch self {
        case .scheduled, .running:
            false
        case .finished, .cancelled, .failed:
            true
        }
    }
}

/// Playback Scheduler가 종료된 이유입니다.
enum PlaybackSchedulerTermination: Equatable {
    case finished
    case cancelled
    case failed
}

/// Session당 하나의 Scheduler Task를 취소하고 상태를 조회하는 내부 Handle입니다.
@MainActor
final class PlaybackSchedulerHandle {
    private let control: PlaybackSchedulerControl
    private var task: Task<Void, Never>?

    /// Handle이 생성한 Scheduler Task의 누적 개수입니다.
    private(set) var createdTaskCount = 0

    /// 아직 Handle이 보관하고 있는 활성 Scheduler Task 수입니다.
    var activeTaskCount: Int {
        task == nil ? 0 : 1
    }

    /// 현재 Scheduler 상태입니다.
    var state: PlaybackSchedulerState {
        control.state
    }

    init(control: PlaybackSchedulerControl) {
        self.control = control
    }

    deinit {
        task?.cancel()
    }

    /// Scheduler Task를 정확히 한 번 보관합니다.
    func install(_ task: Task<Void, Never>) {
        precondition(self.task == nil, "PlaybackSchedulerHandle can install only one task.")
        self.task = task
        createdTaskCount += 1
    }

    /// 재생을 취소하고 Completion을 한 번만 전달합니다.
    func cancel() {
        guard !control.state.isTerminal else {
            return
        }

        control.terminate(.cancelled)
        task?.cancel()
        task = nil
    }

    /// Scheduler Task가 자연스럽게 종료됐을 때 보관한 Task 참조를 해제합니다.
    func taskDidFinish() {
        task = nil
    }
}

/// Scheduler Task와 Handle이 공유하는 MainActor 격리 상태입니다.
@MainActor
final class PlaybackSchedulerControl {
    private(set) var state = PlaybackSchedulerState.scheduled

    private let isSessionValid: @MainActor () -> Bool
    private let onStarted: @MainActor (Duration) -> Void
    private let onBatch: @MainActor (PlaybackStartBatch) -> Void
    private let onCompletion: @MainActor (PlaybackSchedulerTermination) -> Void
    private var didDeliverCompletion = false

    init(
        isSessionValid: @escaping @MainActor () -> Bool,
        onStarted: @escaping @MainActor (Duration) -> Void,
        onBatch: @escaping @MainActor (PlaybackStartBatch) -> Void,
        onCompletion: @escaping @MainActor (PlaybackSchedulerTermination) -> Void
    ) {
        self.isSessionValid = isSessionValid
        self.onStarted = onStarted
        self.onBatch = onBatch
        self.onCompletion = onCompletion
    }

    /// Task 취소와 Session 유효성을 함께 확인합니다.
    func validateExecution() -> Bool {
        guard !state.isTerminal else {
            return false
        }

        guard !Task.isCancelled, isSessionValid() else {
            terminate(.cancelled)
            return false
        }

        return true
    }

    /// Scheduler가 선택한 공통 Origin을 전달합니다.
    func start(at origin: Duration) {
        guard state == .scheduled else {
            return
        }

        onStarted(origin)
    }

    /// 첫 Batch 직전에 실행 상태로 전이하고 Batch를 한 번 전달합니다.
    func render(_ batch: PlaybackStartBatch) {
        guard validateExecution() else {
            return
        }

        if state == .scheduled {
            state = .running
        }

        onBatch(batch)
    }

    /// 종료 상태와 Completion을 정확히 한 번 확정합니다.
    func terminate(_ termination: PlaybackSchedulerTermination) {
        guard !state.isTerminal else {
            return
        }

        switch termination {
        case .finished:
            state = .finished
        case .cancelled:
            state = .cancelled
        case .failed:
            state = .failed
        }

        guard !didDeliverCompletion else {
            return
        }

        didDeliverCompletion = true
        onCompletion(termination)
    }
}
