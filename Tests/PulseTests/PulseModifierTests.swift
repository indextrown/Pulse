import SwiftUI
import Testing
@testable import Pulse

#if os(macOS)
import AppKit

/// `pulse(trigger:)` · `pulseOnAppear(_:)`가 View 하나에 Target을 만들어 연결하고 재생하는지 확인합니다.
///
/// modifier가 만든 Target은 밖에서 보이지 않으므로, 호스팅 전후에 마운트된 TargetID를 비교해 찾습니다.
/// 테스트 호스트에는 화면 갱신이 없어 재생 시작 시점의 슬롯과 상태만 확인합니다.
@MainActor
struct PulseModifierTests {
    private var registry: SwiftUITargetRegistry {
        SwiftUITargetRegistry.shared
    }

    @Test("pulseOnAppear는 나타날 때 그 View의 Target에서 재생을 시작한다")
    func pulseOnAppearPlaysWhenMounted() throws {
        let before = registry.mountedTargetIDs
        let host = host(OnAppearFixture())
        host.settleSwiftUI()

        let target = try #require(registry.mountedTargetIDs.subtracting(before).first)
        let playback = try #require(registry.coordinator.owner(of: target))
        #expect(playback.state == .armed)
        #expect(playback.required == [target])
    }

    @Test("pulse(trigger:)는 처음 나타날 때 재생하지 않고 trigger가 바뀌면 재생한다")
    func pulseTriggerPlaysOnChange() throws {
        let before = registry.mountedTargetIDs
        let host = host(TriggerFixture(trigger: 0))
        host.settleSwiftUI()

        let target = try #require(registry.mountedTargetIDs.subtracting(before).first)
        #expect(registry.coordinator.owner(of: target) == nil)

        host.rootView = AnyView(TriggerFixture(trigger: 1))
        host.settleSwiftUI()

        let playback = try #require(registry.coordinator.owner(of: target))
        #expect(playback.state == .armed)
    }

    @Test("pulse(trigger:)는 trigger가 바뀔 때마다 새 재생이 슬롯을 가져간다")
    func pulseTriggerReplaysWithNewPlayback() throws {
        let before = registry.mountedTargetIDs
        let host = host(TriggerFixture(trigger: 0))
        host.settleSwiftUI()
        let target = try #require(registry.mountedTargetIDs.subtracting(before).first)

        host.rootView = AnyView(TriggerFixture(trigger: 1))
        host.settleSwiftUI()
        let first = try #require(registry.coordinator.owner(of: target))

        host.rootView = AnyView(TriggerFixture(trigger: 2))
        host.settleSwiftUI()
        let second = try #require(registry.coordinator.owner(of: target))

        #expect(first !== second)
        #expect(first.state == .cancelled)
        #expect(second.state == .armed)
    }

    @Test("playsOnAppear를 켜면 나타날 때 재생하고 trigger가 바뀌면 다시 재생한다")
    func pulseTriggerPlaysOnAppearAndChange() throws {
        let before = registry.mountedTargetIDs
        let host = host(TriggerFixture(trigger: 0, playsOnAppear: true))
        host.settleSwiftUI()
        let target = try #require(registry.mountedTargetIDs.subtracting(before).first)
        let first = try #require(registry.coordinator.owner(of: target))

        host.rootView = AnyView(TriggerFixture(trigger: 1, playsOnAppear: true))
        host.settleSwiftUI()
        let second = try #require(registry.coordinator.owner(of: target))

        #expect(first !== second)
        #expect(second.state == .armed)
    }

    @Test("modifier가 만든 Target은 View가 다시 그려져도 같은 ID를 유지한다")
    func modifierTargetKeepsIdentity() throws {
        let before = registry.mountedTargetIDs
        let host = host(TriggerFixture(trigger: 0))
        host.settleSwiftUI()
        let target = try #require(registry.mountedTargetIDs.subtracting(before).first)

        host.rootView = AnyView(TriggerFixture(trigger: 0))
        host.settleSwiftUI()

        #expect(registry.mountedTargetIDs.subtracting(before) == [target])
    }

    @Test("body에서 읽은 isPlaying은 재생이 시작되면 View를 다시 그린다")
    func isPlayingIsObserved() throws {
        let recorder = PlayingRecorder()
        let host = host(PlayingFixture(recorder: recorder))
        host.settleSwiftUI()
        let target = try #require(recorder.target)
        #expect(recorder.values == [false])

        Pulse(target: target) { fadeIn }.play()
        host.settleSwiftUI { recorder.values.last == true }

        #expect(recorder.values.last == true)
    }

    @Test("재생이 Haptic을 부르면 그 Target의 View에 Haptic 요청이 간다")
    func hapticReachesMountedStore() async throws {
        let recorder = PlayingRecorder()
        let host = host(PlayingFixture(recorder: recorder))
        host.settleSwiftUI()
        let target = try #require(recorder.target)
        let playback = Pulse(target: target) { Haptic.success; fadeIn }.play()

        playback.onHaptic?(.success, target.id)
        // 요청은 다음 런루프의 메인 액터 Task로 갑니다. 중첩 런루프에서는 돌지 않아 yield로 차례를 넘깁니다.
        for _ in 0..<100 where target.resolvedStorage.hapticRequest.count == 0 {
            await Task.yield()
        }

        #expect(target.resolvedStorage.hapticRequest == HapticRequest(count: 1, haptic: .success))
    }

    @Test("Haptic만 담은 pulse(trigger:)는 trigger가 바뀌면 Haptic 요청을 한 번 보낸다")
    func hapticOnlyTriggerRequestsHapticOnce() async throws {
        let target = PulseTarget(.hidden)
        let host = host(HapticTriggerFixture(trigger: 0, target: target))
        host.settleSwiftUI()
        #expect(registry.coordinator.owner(of: target.id) == nil)

        host.rootView = AnyView(HapticTriggerFixture(trigger: 1, target: target))
        host.settleSwiftUI()
        let playback = try #require(registry.coordinator.owner(of: target.id))
        #expect(target.isPlaying)

        // 테스트 호스트의 화면 갱신은 믿을 수 없어 TimelineView가 그리는 프레임을 직접 넣습니다.
        // TimelineView와 같은 기준(지금 시각)에서 시작해야 이미 들어온 프레임과 섞여도 원점이 잡힙니다.
        let resting = target.resolvedStorage.values
        let now = Date()
        var drawn: [MotionValues] = []
        for frame in stride(from: 0.0, through: 0.1, by: 0.0167) {
            drawn.append(target.resolvedStorage.draw(owner: playback, at: now.addingTimeInterval(frame)))
        }
        for _ in 0..<100 where target.resolvedStorage.hapticRequest.count == 0 {
            await Task.yield()
        }

        #expect(playback.state == .finished)
        #expect(target.resolvedStorage.hapticRequest == HapticRequest(count: 1, haptic: .success))
        // 그릴 Motion이 없으니 숨긴 Target은 숨긴 값 그대로예요.
        #expect(resting.opacity == 0)
        #expect(drawn.allSatisfy { $0 == resting })
    }

    private func host(_ view: some View) -> NSHostingView<AnyView> {
        let host = NSHostingView(rootView: AnyView(view))
        host.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        return host
    }
}

private let fadeIn = Motion(
    properties: [.opacity(from: 0, to: 1)],
    easing: .bezier(.out),
    duration: 0.2
)

@MainActor
private struct OnAppearFixture: View {
    var body: some View {
        Color.clear
            .pulseOnAppear {
                fadeIn
            }
    }
}

@MainActor
private struct TriggerFixture: View {
    let trigger: Int
    var playsOnAppear = false

    var body: some View {
        Color.clear
            .pulse(trigger: trigger, playsOnAppear: playsOnAppear) {
                fadeIn
            }
    }
}
@MainActor
private struct HapticTriggerFixture: View {
    let trigger: Int
    let target: PulseTarget

    var body: some View {
        Color.clear
            .pulse(trigger: trigger, target: target) {
                Haptic.success
            }
    }
}

@MainActor
private final class PlayingRecorder {
    var target: PulseTarget?
    var values: [Bool] = []
}

@MainActor
private struct PlayingFixture: View {
    let recorder: PlayingRecorder
    @PulseTarget private var target

    var body: some View {
        let isPlaying = target.isPlaying
        recorder.values.append(isPlaying)
        return Color.clear
            .pulseTarget(target)
            .onAppear {
                recorder.target = target
            }
    }
}
#endif

#if os(macOS)
/// `pulseReduceMotion(.always)`이면 `.pulseTarget`이 움직임 값을 끝값으로 그리는지 확인합니다.
@MainActor
struct ReduceMotionAdapterTests {
    @Test("pulseReduceMotion(.always)이면 첫 body의 움직임 값이 끝값이다")
    func reduceMotionDrawsSettledMovement() throws {
        let recorder = ReduceRecorder()
        let host = NSHostingView(rootView: ReduceFixture(recorder: recorder).pulseReduceMotion(.always))
        host.frame = NSRect(x: 0, y: 0, width: 100, height: 100)

        host.settleSwiftUI {
            recorder.target?.values == MotionValues(opacity: 0, translateY: 4)
        }

        // 동작 줄이기가 없으면 시작값 8, 줄이면 끝값 4입니다. 재생 전 값(0)과도 다릅니다.
        let target = try #require(recorder.target)
        #expect(target.values == MotionValues(opacity: 0, translateY: 4))
    }
}

@MainActor
private final class ReduceRecorder {
    var target: PulseTarget?
}

@MainActor
private struct ReduceFixture: View {
    let recorder: ReduceRecorder
    @PulseTarget(.hidden) private var target

    var body: some View {
        Color.clear
            .pulseTarget(target)
            .onAppear {
                recorder.target = target
                Pulse(target: target) {
                    Motion(
                        properties: [.opacity(from: 0, to: 1), .translateY(from: 8, to: 4)],
                        easing: .bezier(.out),
                        duration: 0.2
                    )
                }
                .play()
            }
    }
}
#endif
