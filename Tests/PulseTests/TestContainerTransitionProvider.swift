@testable import Pulse

@MainActor
final class TestContainerTransitionProvider:
    SwiftUIContainerTransitionProvider
{
    private let result: SwiftUIContainerTransitionStartResult
    private(set) var requestCount = 0

    init(result: SwiftUIContainerTransitionStartResult) {
        self.result = result
    }

    func awaitActiveTransitionStart() async
        -> SwiftUIContainerTransitionStartResult
    {
        requestCount += 1
        return result
    }
}
