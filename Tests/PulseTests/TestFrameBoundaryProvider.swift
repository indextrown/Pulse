@testable import Pulse

/// Presentation Gate 테스트가 실제 DisplayLink 없이 Frame을 직접 진행합니다.
@MainActor
final class TestFrameBoundaryProvider: SwiftUIFrameBoundaryProvider {
    private struct RequestCountWaiter {
        let expectedCount: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private var frameContinuations: [CheckedContinuation<Void, Never>] = []
    private var requestCountWaiters: [RequestCountWaiter] = []
    private(set) var requestCount = 0

    func nextFrame() async {
        await withCheckedContinuation { continuation in
            requestCount += 1
            frameContinuations.append(continuation)
            notifyRequestCountWaiters()
        }
    }

    func advanceFrame() {
        precondition(!frameContinuations.isEmpty, "No frame request is pending.")
        frameContinuations.removeFirst().resume()
    }

    func waitUntilRequestCount(_ expectedCount: Int) async {
        guard requestCount != expectedCount else {
            return
        }

        await withCheckedContinuation { continuation in
            requestCountWaiters.append(
                RequestCountWaiter(
                    expectedCount: expectedCount,
                    continuation: continuation
                )
            )
        }
    }

    private func notifyRequestCountWaiters() {
        var remainingWaiters: [RequestCountWaiter] = []

        for waiter in requestCountWaiters {
            if waiter.expectedCount == requestCount {
                waiter.continuation.resume()
            } else {
                remainingWaiters.append(waiter)
            }
        }

        requestCountWaiters = remainingWaiters
    }
}
