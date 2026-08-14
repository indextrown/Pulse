import Foundation
@testable import Pulse

/// Scheduler 테스트가 실제 시간을 기다리지 않고 Deadline을 직접 진행하는 Clock입니다.
actor TestPlaybackClock: PlaybackClock {
    private struct Sleeper {
        let id: UUID
        let deadline: Duration
        let order: Int
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct SleeperCountWaiter {
        let expectedCount: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private var currentInstant: Duration
    private var sleepers: [UUID: Sleeper] = [:]
    private var nextSleeperOrder = 0
    private var deadlineWaiters: [Duration: [CheckedContinuation<Void, Never>]] = [:]
    private var sleeperCountWaiters: [SleeperCountWaiter] = []
    private var requestedDeadlines: [Duration] = []

    init(now: Duration = .zero) {
        self.currentInstant = now
    }

    func now() async -> Duration {
        currentInstant
    }

    func sleep(until deadline: Duration) async throws {
        requestedDeadlines.append(deadline)

        guard deadline > currentInstant else {
            try Task.checkCancellation()
            return
        }

        try Task.checkCancellation()
        let sleeperID = UUID()

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<Void, any Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }

                sleepers[sleeperID] = Sleeper(
                    id: sleeperID,
                    deadline: deadline,
                    order: nextSleeperOrder,
                    continuation: continuation
                )
                nextSleeperOrder += 1
                notifyDeadlineWaiters(for: deadline)
                notifySleeperCountWaiters()
            }
        } onCancel: {
            Task {
                await self.cancelSleep(id: sleeperID)
            }
        }
    }

    /// 현재 시각을 지정한 Duration만큼 진행하고 지난 Deadline의 대기를 깨웁니다.
    func advance(by duration: Duration) {
        precondition(duration >= .zero, "TestPlaybackClock cannot move backwards.")
        advance(to: currentInstant + duration)
    }

    /// 현재 시각을 지정한 절대 시각까지 진행합니다.
    func advance(to instant: Duration) {
        precondition(instant >= currentInstant, "TestPlaybackClock cannot move backwards.")
        currentInstant = instant

        let readySleepers = sleepers.values
            .filter { $0.deadline <= currentInstant }
            .sorted { lhs, rhs in
                if lhs.deadline == rhs.deadline {
                    return lhs.order < rhs.order
                }

                return lhs.deadline < rhs.deadline
            }

        for sleeper in readySleepers {
            sleepers.removeValue(forKey: sleeper.id)
            sleeper.continuation.resume()
        }

        notifySleeperCountWaiters()
    }

    /// Scheduler가 특정 Deadline에 실제로 대기할 때까지 기다립니다.
    func waitUntilSleeping(at deadline: Duration) async {
        guard !sleepers.values.contains(where: { $0.deadline == deadline }) else {
            return
        }

        await withCheckedContinuation { continuation in
            deadlineWaiters[deadline, default: []].append(continuation)
        }
    }

    /// Clock이 보관한 대기 수가 기대값이 될 때까지 기다립니다.
    func waitUntilSleeperCount(_ expectedCount: Int) async {
        guard sleepers.count != expectedCount else {
            return
        }

        await withCheckedContinuation { continuation in
            sleeperCountWaiters.append(
                SleeperCountWaiter(
                    expectedCount: expectedCount,
                    continuation: continuation
                )
            )
        }
    }

    func pendingDeadlinesSnapshot() -> [Duration] {
        sleepers.values.map(\.deadline).sorted()
    }

    func requestedDeadlinesSnapshot() -> [Duration] {
        requestedDeadlines
    }

    private func cancelSleep(id: UUID) {
        guard let sleeper = sleepers.removeValue(forKey: id) else {
            return
        }

        sleeper.continuation.resume(throwing: CancellationError())
        notifySleeperCountWaiters()
    }

    private func notifyDeadlineWaiters(for deadline: Duration) {
        let waiters = deadlineWaiters.removeValue(forKey: deadline) ?? []

        for waiter in waiters {
            waiter.resume()
        }
    }

    private func notifySleeperCountWaiters() {
        var remainingWaiters: [SleeperCountWaiter] = []

        for waiter in sleeperCountWaiters {
            if waiter.expectedCount == sleepers.count {
                waiter.continuation.resume()
            } else {
                remainingWaiters.append(waiter)
            }
        }

        sleeperCountWaiters = remainingWaiters
    }
}
