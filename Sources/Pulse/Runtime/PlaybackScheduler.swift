/// 불변 Playback Plan을 하나의 Origin과 절대 Deadline으로 실행합니다.
///
/// Scheduler는 MainActor에서 Session당 Task 하나를 만들지만 Clock 대기 중에는 MainActor
/// Thread를 점유하지 않습니다. SwiftUI, Target Store와 Timeline 관계는 참조하지 않습니다.
@MainActor
struct PlaybackScheduler {
    private let clock: any PlaybackClock

    init(clock: any PlaybackClock = SystemPlaybackClock()) {
        self.clock = clock
    }

    /// Playback Plan 재생을 시작하고 취소 가능한 Handle을 반환합니다.
    ///
    /// - Parameters:
    ///   - plan: Compiler가 Offset과 Batch를 확정한 불변 실행 계획입니다.
    ///   - isSessionValid: Cancel, Replay와 Lease 변경을 Scheduler 경계에서 확인하는 Port입니다.
    ///   - onStarted: Scheduler가 선택한 공통 Origin을 전달합니다.
    ///   - onBatch: 같은 Offset의 Motion을 하나의 Batch로 전달합니다.
    ///   - onCompletion: 종료 이유를 정확히 한 번 전달합니다.
    func start(
        plan: CompiledPlaybackPlan,
        isSessionValid: @escaping @MainActor () -> Bool = { true },
        onStarted: @escaping @MainActor (Duration) -> Void = { _ in },
        onBatch: @escaping @MainActor (PlaybackStartBatch) -> Void,
        onCompletion: @escaping @MainActor (PlaybackSchedulerTermination) -> Void
    ) -> PlaybackSchedulerHandle {
        let control = PlaybackSchedulerControl(
            isSessionValid: isSessionValid,
            onStarted: onStarted,
            onBatch: onBatch,
            onCompletion: onCompletion
        )
        let handle = PlaybackSchedulerHandle(control: control)
        let clock = self.clock
        let task = Task { @MainActor [control, weak handle] in
            await Self.run(
                plan: plan,
                clock: clock,
                control: control
            )
            handle?.taskDidFinish()
        }

        handle.install(task)
        return handle
    }

    private static func run(
        plan: CompiledPlaybackPlan,
        clock: any PlaybackClock,
        control: PlaybackSchedulerControl
    ) async {
        let origin = await clock.now()

        guard control.validateExecution() else {
            return
        }

        control.start(at: origin)

        do {
            for batch in plan.startBatches {
                if batch.offset > .zero {
                    let deadline = clock.deadline(
                        from: origin,
                        offset: batch.offset
                    )
                    try await clock.sleep(until: deadline)
                }

                guard control.validateExecution() else {
                    return
                }

                control.render(batch)
            }

            if plan.totalDuration > .zero {
                let finishDeadline = clock.deadline(
                    from: origin,
                    offset: plan.totalDuration
                )
                try await clock.sleep(until: finishDeadline)
            }

            guard control.validateExecution() else {
                return
            }

            control.terminate(.finished)
        } catch is CancellationError {
            control.terminate(.cancelled)
        } catch {
            control.terminate(.failed)
        }
    }
}
