import Foundation
import SwiftUI
import Testing
@testable import Pulse

#if os(macOS)
import AppKit
#endif

/// SwiftUI Adapter가 `PulsePlayback` · `PlaybackCoordinator`로 재생을 시작하고 Target을 찾는지 확인합니다.
///
/// 테스트 호스트에는 화면 갱신이 없어 `TimelineView`가 프레임을 공급하지 않습니다. 그래서 첫 body에
/// 그린 값과 재생 시작 시점의 슬롯 · required만 확인합니다. 프레임 진행은 PulseCoreTests가 맡습니다.
@MainActor
struct PulseTargetAdapterTests {
    private var coordinator: PlaybackCoordinator {
        SwiftUITargetRegistry.shared.coordinator
    }

    @Test("play()는 Target 슬롯을 가진 PulsePlayback을 돌려준다")
    func playReturnsPlayback() {
        let target = PulseTarget()
        let pulse = Pulse(target: target) {
            fadeIn
        }

        let playback = pulse.play()

        #expect(playback.state == .armed)
        #expect(coordinator.owner(of: target.id) === playback)
        #expect(target.isPlaying)
    }

    @Test("Timeline.play()도 Plan의 모든 Target 슬롯을 가진 PulsePlayback을 돌려준다")
    func timelinePlayReturnsPlayback() {
        let title = PulseTarget()
        let card = PulseTarget()
        let timeline = Timeline {
            parallel {
                Pulse(target: title) { fadeIn }
                Pulse(target: card) { fadeIn }
            }
        }

        let playback = timeline.play()

        #expect(playback.targets == [title.id, card.id])
        #expect(coordinator.owner(of: title.id) === playback)
        #expect(coordinator.owner(of: card.id) === playback)
    }

    @Test("PulseTarget.cancel()은 그 Target만 재생에서 빼고 슬롯을 비운다")
    func targetCancelReleasesOnlyItsSlot() {
        let title = PulseTarget()
        let card = PulseTarget()
        let playback = Timeline {
            parallel {
                Pulse(target: title) { fadeIn }
                Pulse(target: card) { fadeIn }
            }
        }
        .play()

        title.cancel()

        #expect(coordinator.owner(of: title.id) == nil)
        #expect(!title.isPlaying)
        #expect(playback.targets == [card.id])
        #expect(playback.state == .armed)
    }

    @Test("interruption이 ignore이면 재생 중인 Target에 새 재생을 시작하지 않는다")
    func ignorePolicyKeepsCurrentPlayback() {
        let target = PulseTarget()
        let first = Pulse(target: target) { fadeIn }.play()

        let ignored = Pulse(target: target, interruption: .ignore) { fadeIn }.play()
        #expect(ignored === first)
        #expect(coordinator.owner(of: target.id) === first)

        let replaced = Pulse(target: target) { fadeIn }.play()
        #expect(replaced !== first)
        #expect(first.state == .cancelled)
    }

    @Test("interruption이 ignore여도 Target이 재생 중이 아니면 새로 재생한다")
    func ignorePolicyStartsWhenIdle() {
        let target = PulseTarget()
        let first = Pulse(target: target) { fadeIn }.play()
        first.cancel()

        let next = Pulse(target: target, interruption: .ignore) { fadeIn }.play()

        #expect(next !== first)
        #expect(coordinator.owner(of: target.id) === next)
    }

#if os(macOS)
    @Test(".hidden Target은 첫 body를 opacity 0으로 그린다")
    func hiddenTargetDrawsTransparentFirstBody() {
        let recorder = DrawRecorder()
        let host = host(HiddenTargetFixture(recorder: recorder))

        host.layoutSubtreeIfNeeded()

        #expect(recorder.firstOpacity == 0)
        #expect(recorder.target?.values == MotionValues(opacity: 0))
    }

    @Test(
        "onAppear에서 재생하면 첫 body는 첫 Motion의 시작값을 그린다",
        .disabled(
            if: ProcessInfo.processInfo.environment["CI"] != nil,
            "macOS 15 CI(Xcode 26.3)의 창 없는 호스트에서는 2초를 기다려도 다시 그리지 않았어요. 로컬 macOS와 iOS 실기기에서는 확인했어요"
        )
    )
    func playOnAppearDrawsStartValues() {
        let recorder = DrawRecorder()
        // AnyView로 감싸지 않고 바로 호스팅합니다. macOS 15 CI에서는 AnyView 호스트가 onAppear 재생 뒤
        // 다시 그리지 않았고, 같은 구조를 바로 호스팅한 동작 줄이기 테스트는 다시 그렸습니다.
        let host = NSHostingView(rootView: PlayOnAppearFixture(recorder: recorder))
        host.frame = NSRect(x: 0, y: 0, width: 100, height: 100)

        host.settleSwiftUI {
            recorder.target?.values == MotionValues(opacity: 0, translateY: 8)
        }

        let target = try! #require(recorder.target)
        #expect(coordinator.owner(of: target.id)?.state == .armed)
        #expect(target.values == MotionValues(opacity: 0, translateY: 8))
    }

    @Test("마운트되지 않은 Target은 원점에 필요한 Target에서 빠진다")
    func unmountedTargetIsNotRequired() {
        let recorder = DrawRecorder()
        let host = host(HiddenTargetFixture(recorder: recorder))
        host.layoutSubtreeIfNeeded()
        let mounted = try! #require(recorder.target)
        let unmounted = PulseTarget()

        let playback = Timeline {
            parallel {
                Pulse(target: mounted) { fadeIn }
                Pulse(target: unmounted) { fadeIn }
            }
        }
        .play()

        #expect(playback.required == [mounted.id])
        #expect(playback.targets == [mounted.id, unmounted.id])
    }

    @Test("TargetID로 만든 Pulse도 같은 ID로 마운트된 Target에서 재생된다")
    func targetIDPulsePlaysOnMountedTarget() {
        let id = TargetID(UUID().uuidString)
        let recorder = DrawRecorder()
        let host = host(NamedTargetFixture(id: id, recorder: recorder))
        host.layoutSubtreeIfNeeded()

        let playback = Pulse(target: id, motions: [fadeIn]).play()

        #expect(playback.required == [id])
        #expect(coordinator.owner(of: id) === playback)
        #expect(recorder.target?.isPlaying == true)
    }

    @Test("View가 사라지면 그 Target 슬롯을 비운다")
    func unmountReleasesSlot() {
        let recorder = DrawRecorder()
        let host = host(HiddenTargetFixture(recorder: recorder))
        host.layoutSubtreeIfNeeded()
        let target = try! #require(recorder.target)
        let playback = Pulse(target: target) { fadeIn }.play()

        host.rootView = AnyView(Color.clear)
        host.layoutSubtreeIfNeeded()

        #expect(coordinator.owner(of: target.id) == nil)
        #expect(playback.state == .cancelled)
    }

    private func host(_ view: some View) -> NSHostingView<AnyView> {
        let host = NSHostingView(rootView: AnyView(view))
        host.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        return host
    }
#endif

    private var fadeIn: Motion {
        Motion(properties: [.opacity(from: 0, to: 1)], easing: .bezier(.out), duration: 0.2)
    }
}

#if os(macOS)
@MainActor
private final class DrawRecorder {
    var target: PulseTarget?
    var firstOpacity: Double?
}

/// `.pulseTarget`의 `TimelineView`가 그린 값은 Store의 `values`에 남으므로, 첫 body 뒤 `onAppear`에서
/// `target.values`를 읽어 그린 값을 확인합니다.
@MainActor
private struct HiddenTargetFixture: View {
    let recorder: DrawRecorder
    @PulseTarget(.hidden) private var target

    var body: some View {
        Color.clear
            .pulseTarget(target)
            .onAppear {
                recorder.target = target
                recorder.firstOpacity = recorder.firstOpacity ?? target.values.opacity
            }
    }
}

@MainActor
private struct PlayOnAppearFixture: View {
    let recorder: DrawRecorder
    @PulseTarget(.hidden) private var target

    var body: some View {
        Color.clear
            .pulseTarget(target)
            .onAppear {
                recorder.target = target
                Pulse(target: target) {
                    Motion(
                        properties: [.opacity(from: 0, to: 1), .translateY(from: 8, to: 0)],
                        easing: .bezier(.out),
                        duration: 0.2
                    )
                }
                .play()
            }
    }
}

@MainActor
private struct NamedTargetFixture: View {
    let recorder: DrawRecorder
    @State private var target: PulseTarget

    init(id: TargetID, recorder: DrawRecorder) {
        self.recorder = recorder
        _target = State(initialValue: PulseTarget(id: id))
    }

    var body: some View {
        Color.clear
            .pulseTarget(target)
            .onAppear {
                recorder.target = target
            }
    }
}
#endif
