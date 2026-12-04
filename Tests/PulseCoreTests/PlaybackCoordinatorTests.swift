import Foundation
import Testing
@testable import PulseCore

/// Target마다 재생 슬롯 하나를 두고 최신 요청이 이기는지 확인합니다.
@MainActor
struct PlaybackCoordinatorTests {
    private let title = TargetID("title")
    private let card = TargetID("card")
    private let list = TargetID("list")

    @Test("같은 Target을 다시 재생하면 이전 재생은 슬롯을 잃고 cancelled가 된다")
    func replayTakesSlot() throws {
        let coordinator = PlaybackCoordinator()
        let plan = try makePlan([title])

        let first = coordinator.start(plan, mounted: [title])
        let second = coordinator.start(plan, mounted: [title])

        #expect(coordinator.owner(of: title) === second)
        #expect(first.state == .cancelled)
        #expect(first.targets.isEmpty)
        #expect(second.state == .armed)
    }

    @Test("일부 Target만 겹치는 두 Timeline은 겹친 Target만 넘겨준다")
    func partialOverlapMovesOnlySharedTargets() throws {
        let coordinator = PlaybackCoordinator()

        let first = coordinator.start(try makePlan([title, card]), mounted: [title, card])
        let second = coordinator.start(try makePlan([card, list]), mounted: [card, list])

        #expect(coordinator.owner(of: title) === first)
        #expect(coordinator.owner(of: card) === second)
        #expect(coordinator.owner(of: list) === second)
        #expect(first.targets == [title])
        #expect(first.state == .armed)

        // first가 마지막 Target까지 잃으면 cancelled입니다.
        _ = coordinator.start(try makePlan([title]), mounted: [title])
        #expect(first.state == .cancelled)
    }

    @Test("재생을 시작할 때 마운트된 Target만 원점에 필요하다")
    func requiredIsMountedTargets() throws {
        let coordinator = PlaybackCoordinator()

        let playback = coordinator.start(try makePlan([title, card]), mounted: [title, list])

        #expect(playback.required == [title])
        #expect(playback.targets == [title, card])
        #expect(coordinator.owner(of: card) === playback)
    }

    @Test("Target을 놓으면 슬롯이 비고 재생에서도 빠진다")
    func releaseClearsSlot() throws {
        let coordinator = PlaybackCoordinator()
        let playback = coordinator.start(try makePlan([title, card]), mounted: [title, card])

        coordinator.release(card)

        #expect(coordinator.owner(of: card) == nil)
        #expect(playback.targets == [title])
        #expect(playback.required == [title])
        #expect(coordinator.playbackCount == 1)

        coordinator.release(title)
        #expect(playback.state == .cancelled)
        #expect(coordinator.playbackCount == 0)
    }

    @Test("Replay 100회 뒤 남는 재생은 최신 하나뿐이고 이전 재생은 메모리에서 사라진다")
    func hundredReplaysLeaveNoStalePlayback() throws {
        let coordinator = PlaybackCoordinator()
        let plan = try makePlan([title, card])
        var previous: [WeakPlayback] = []

        for _ in 0..<100 {
            previous.append(WeakPlayback(coordinator.start(plan, mounted: [title, card])))
        }

        #expect(coordinator.playbackCount == 1)
        #expect(previous.dropLast().allSatisfy { $0.value == nil })
        #expect(coordinator.owner(of: title) === previous.last?.value)

        coordinator.release(title)
        coordinator.release(card)
        #expect(coordinator.playbackCount == 0)
        #expect(previous.allSatisfy { $0.value == nil })
    }

    private func makePlan(_ targets: [TargetID]) throws -> MotionPlan {
        let pulses = targets.map { target in
            TimelineNode.pulse(Pulse(target: target) {
                Motion(properties: [.opacity(from: 0, to: 1)], easing: .bezier(.out), duration: 0.3)
            })
        }
        return try MotionPlan.compile(PlaybackDefinitionSnapshot(timeline: Timeline { TimelineNode.parallel(pulses) }))
    }
}

@MainActor
private final class WeakPlayback {
    weak var value: PulsePlayback?

    init(_ value: PulsePlayback) {
        self.value = value
    }
}
