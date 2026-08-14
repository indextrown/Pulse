import Foundation
import Testing
@testable import Pulse

struct PlaybackSchedulerTests {
    @Test("Scheduler는 하나의 Origin에서 절대 Deadline을 계산한다")
    @MainActor
    func schedulerUsesAbsoluteDeadlinesFromOneOrigin() async throws {
        let clock = TestPlaybackClock(now: .seconds(10))
        let recorder = SchedulerEventRecorder()
        let plan = try makePlan([
            (target: "first", offset: 1, duration: 0.5),
            (target: "second", offset: 2, duration: 0.5),
        ])
        let handle = start(plan: plan, clock: clock, recorder: recorder)

        await recorder.waitForStarted()
        #expect(recorder.origins == [.seconds(10)])
        #expect(handle.state == .scheduled)
        await clock.waitUntilSleeping(at: .seconds(11))

        await clock.advance(by: .seconds(0.9))
        #expect(recorder.batches.isEmpty)

        await clock.advance(by: .seconds(0.1))
        await recorder.waitForBatchCount(1)
        #expect(handle.state == .running)
        await clock.waitUntilSleeping(at: .seconds(12))

        await clock.advance(by: .seconds(1))
        await recorder.waitForBatchCount(2)
        await clock.waitUntilSleeping(at: .seconds(12.5))

        await clock.advance(by: .seconds(0.4))
        #expect(recorder.completions.isEmpty)

        await clock.advance(by: .seconds(0.1))
        await recorder.waitForCompletionCount(1)

        #expect(recorder.batches.map(\.offset) == [.seconds(1), .seconds(2)])
        #expect(recorder.completions == [.finished])
        #expect(handle.state == .finished)
        #expect(handle.createdTaskCount == 1)
        #expect(handle.activeTaskCount == 0)
        #expect(await clock.requestedDeadlinesSnapshot() == [
            .seconds(11),
            .seconds(12),
            .seconds(12.5),
        ])
    }

    @Test("Offset 0과 같은 Offset Motion은 대기 없이 하나의 Batch로 전달한다")
    @MainActor
    func zeroOffsetBatchRendersWithoutInitialSleep() async throws {
        let clock = TestPlaybackClock()
        let recorder = SchedulerEventRecorder()
        let plan = try makePlan([
            (target: "first", offset: 0, duration: 0.2),
            (target: "second", offset: 0, duration: 0.2),
        ])
        let handle = start(plan: plan, clock: clock, recorder: recorder)

        await recorder.waitForBatchCount(1)
        let batch = try #require(recorder.batches.first)

        #expect(batch.offset == .zero)
        #expect(batch.motions.count == 2)
        #expect(batch.motions.map(\.declarationIndex) == [0, 1])
        await clock.waitUntilSleeping(at: .seconds(0.2))
        #expect(await clock.requestedDeadlinesSnapshot() == [.seconds(0.2)])

        await clock.advance(by: .seconds(0.2))
        await recorder.waitForCompletionCount(1)

        #expect(handle.state == .finished)
        #expect(recorder.completions == [.finished])
    }

    @Test("늦은 Wake-up은 다음 Deadline을 밀지 않는다")
    @MainActor
    func lateWakeUpKeepsOriginalDeadlines() async throws {
        let clock = TestPlaybackClock()
        let recorder = SchedulerEventRecorder()
        let plan = try makePlan([
            (target: "first", offset: 0.1, duration: 0.1),
            (target: "second", offset: 0.2, duration: 0.1),
            (target: "third", offset: 0.3, duration: 0.1),
        ])
        let handle = start(plan: plan, clock: clock, recorder: recorder)

        await clock.waitUntilSleeping(at: .seconds(0.1))
        await clock.advance(by: .seconds(0.25))
        await recorder.waitForBatchCount(2)
        await clock.waitUntilSleeping(at: .seconds(0.3))

        #expect(recorder.batches.map(\.offset) == [.seconds(0.1), .seconds(0.2)])
        #expect(await clock.requestedDeadlinesSnapshot() == [
            .seconds(0.1),
            .seconds(0.2),
            .seconds(0.3),
        ])

        await clock.advance(to: .seconds(0.3))
        await recorder.waitForBatchCount(3)
        await clock.waitUntilSleeping(at: .seconds(0.4))
        await clock.advance(to: .seconds(0.4))
        await recorder.waitForCompletionCount(1)

        #expect(recorder.completions == [.finished])
        #expect(handle.state == .finished)
        #expect(handle.activeTaskCount == 0)
    }

    @Test("Cancel은 대기를 제거하고 이후 Batch와 중복 Completion을 막는다")
    @MainActor
    func cancellationStopsPendingEventsAndCleansWaiter() async throws {
        let clock = TestPlaybackClock()
        let recorder = SchedulerEventRecorder()
        let plan = try makePlan([
            (target: "hero", offset: 1, duration: 1),
        ])
        let handle = start(plan: plan, clock: clock, recorder: recorder)

        await clock.waitUntilSleeping(at: .seconds(1))
        handle.cancel()
        handle.cancel()
        await clock.waitUntilSleeperCount(0)
        await clock.advance(by: .seconds(3))

        #expect(handle.state == .cancelled)
        #expect(handle.activeTaskCount == 0)
        #expect(recorder.batches.isEmpty)
        #expect(recorder.completions == [.cancelled])
        #expect(await clock.pendingDeadlinesSnapshot().isEmpty)
    }

    @Test("Session 유효성을 잃은 Scheduler는 깨어난 뒤 Batch를 전달하지 않는다")
    @MainActor
    func invalidSessionStopsBeforeRendering() async throws {
        let clock = TestPlaybackClock()
        let recorder = SchedulerEventRecorder()
        let plan = try makePlan([
            (target: "hero", offset: 1, duration: 0.2),
        ])
        let validity = SessionValidityProbe()
        let scheduler = PlaybackScheduler(clock: clock)
        let handle = scheduler.start(
            plan: plan,
            isSessionValid: { validity.isValid },
            onStarted: recorder.recordStarted,
            onBatch: recorder.recordBatch,
            onCompletion: recorder.recordCompletion
        )

        await clock.waitUntilSleeping(at: .seconds(1))
        validity.isValid = false
        await clock.advance(to: .seconds(1))
        await recorder.waitForCompletionCount(1)

        #expect(handle.state == .cancelled)
        #expect(recorder.batches.isEmpty)
        #expect(recorder.completions == [.cancelled])
    }

    @Test("Clock 실패는 Batch를 전달하지 않고 failed로 한 번 종료한다")
    @MainActor
    func clockFailureEndsSchedulerOnce() async throws {
        let clock = FailingPlaybackClock()
        let recorder = SchedulerEventRecorder()
        let plan = try makePlan([
            (target: "hero", offset: 1, duration: 0.2),
        ])
        let handle = start(plan: plan, clock: clock, recorder: recorder)

        await recorder.waitForCompletionCount(1)
        handle.cancel()

        #expect(handle.state == .failed)
        #expect(recorder.batches.isEmpty)
        #expect(recorder.completions == [.failed])
        #expect(handle.activeTaskCount == 0)
    }

    @Test("빈 Plan은 Renderer와 Clock 대기 없이 종료한다")
    @MainActor
    func emptyPlanFinishesWithoutRenderingOrSleeping() async {
        let clock = TestPlaybackClock(now: .seconds(3))
        let recorder = SchedulerEventRecorder()
        let plan = CompiledPlaybackPlan(
            tracks: [:],
            startBatches: [],
            targetIDs: [],
            totalDuration: .zero
        )
        let handle = start(plan: plan, clock: clock, recorder: recorder)

        await recorder.waitForCompletionCount(1)

        #expect(recorder.origins == [.seconds(3)])
        #expect(recorder.batches.isEmpty)
        #expect(recorder.completions == [.finished])
        #expect(handle.createdTaskCount == 1)
        #expect(handle.activeTaskCount == 0)
        #expect(await clock.requestedDeadlinesSnapshot().isEmpty)
    }

    @Test("Motion 10000개와 Target 1000개도 Scheduler Task 하나를 만든다")
    @MainActor
    func largePlanCreatesOneSchedulerTask() throws {
        let clock = TestPlaybackClock()
        let recorder = SchedulerEventRecorder()
        let pulses = (0..<1_000).map { targetIndex in
            Pulse(
                target: TargetID("target-\(targetIndex)"),
                motions: (0..<10).map { _ in motion(duration: 0.01) }
            )
        }
        let timeline = Timeline {
            TimelineNode.parallel(pulses.map(TimelineNode.pulse))
        }
        let plan = try timeline.makeCompiledPlaybackPlan()
        let handle = start(plan: plan, clock: clock, recorder: recorder)

        #expect(plan.startBatches.flatMap(\.motions).count == 10_000)
        #expect(plan.targetIDs.count == 1_000)
        #expect(handle.createdTaskCount == 1)
        #expect(handle.activeTaskCount == 1)

        handle.cancel()
        #expect(handle.activeTaskCount == 0)
        #expect(recorder.completions == [.cancelled])
    }

    @MainActor
    private func start(
        plan: CompiledPlaybackPlan,
        clock: any PlaybackClock,
        recorder: SchedulerEventRecorder
    ) -> PlaybackSchedulerHandle {
        PlaybackScheduler(clock: clock).start(
            plan: plan,
            onStarted: recorder.recordStarted,
            onBatch: recorder.recordBatch,
            onCompletion: recorder.recordCompletion
        )
    }

    private func makePlan(
        _ entries: [(target: String, offset: Double, duration: Double)]
    ) throws -> CompiledPlaybackPlan {
        let nodes = entries.map { entry in
            TimelineNode.pulse(
                Pulse(
                    target: TargetID(entry.target),
                    motions: [
                        motion(
                            duration: entry.duration,
                            delay: entry.offset
                        ),
                    ]
                )
            )
        }
        let timeline = Timeline {
            TimelineNode.parallel(nodes)
        }

        return try timeline.makeCompiledPlaybackPlan()
    }

    private func motion(
        duration: Double,
        delay: Double = 0
    ) -> Motion {
        Motion(
            properties: [.opacity(from: 0, to: 1)],
            easing: .bezier(.ease),
            duration: duration,
            delay: delay
        )
    }
}

private struct FailingPlaybackClock: PlaybackClock {
    private enum Failure: Error {
        case expected
    }

    func now() async -> Duration {
        .zero
    }

    func sleep(until deadline: Duration) async throws {
        throw Failure.expected
    }
}

@MainActor
private final class SessionValidityProbe {
    var isValid = true
}

@MainActor
private final class SchedulerEventRecorder {
    private struct CountWaiter {
        let expectedCount: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private(set) var origins: [Duration] = []
    private(set) var batches: [PlaybackStartBatch] = []
    private(set) var completions: [PlaybackSchedulerTermination] = []

    private var startedWaiters: [CheckedContinuation<Void, Never>] = []
    private var batchWaiters: [CountWaiter] = []
    private var completionWaiters: [CountWaiter] = []

    func recordStarted(_ origin: Duration) {
        origins.append(origin)
        let waiters = startedWaiters
        startedWaiters.removeAll()

        for waiter in waiters {
            waiter.resume()
        }
    }

    func recordBatch(_ batch: PlaybackStartBatch) {
        batches.append(batch)
        notifyCountWaiters(&batchWaiters, currentCount: batches.count)
    }

    func recordCompletion(_ termination: PlaybackSchedulerTermination) {
        completions.append(termination)
        notifyCountWaiters(&completionWaiters, currentCount: completions.count)
    }

    func waitForStarted() async {
        guard origins.isEmpty else {
            return
        }

        await withCheckedContinuation { continuation in
            startedWaiters.append(continuation)
        }
    }

    func waitForBatchCount(_ expectedCount: Int) async {
        guard batches.count < expectedCount else {
            return
        }

        await withCheckedContinuation { continuation in
            batchWaiters.append(
                CountWaiter(
                    expectedCount: expectedCount,
                    continuation: continuation
                )
            )
        }
    }

    func waitForCompletionCount(_ expectedCount: Int) async {
        guard completions.count < expectedCount else {
            return
        }

        await withCheckedContinuation { continuation in
            completionWaiters.append(
                CountWaiter(
                    expectedCount: expectedCount,
                    continuation: continuation
                )
            )
        }
    }

    private func notifyCountWaiters(
        _ waiters: inout [CountWaiter],
        currentCount: Int
    ) {
        var remainingWaiters: [CountWaiter] = []

        for waiter in waiters {
            if currentCount >= waiter.expectedCount {
                waiter.continuation.resume()
            } else {
                remainingWaiters.append(waiter)
            }
        }

        waiters = remainingWaiters
    }
}
