@MainActor
protocol PulsePlaybackSession: AnyObject {
    func cancel(target: TargetID)
    func isPlaying(target: TargetID) -> Bool
}

@MainActor
protocol PulsePlaybackTarget: AnyObject {
    var id: TargetID { get }

    func activate(_ session: any PulsePlaybackSession)
    func performWhenReadyForPlayback(
        _ action: @escaping @MainActor () -> Void
    )
    func reset(using motion: Motion)
    func applyStartValues(of motion: Motion)
    func applyEndValues(of motion: Motion)
}

@MainActor
final class PulsePlaybackTargetReference {
    weak var target: (any PulsePlaybackTarget)?

    init(target: any PulsePlaybackTarget) {
        self.target = target
    }
}
