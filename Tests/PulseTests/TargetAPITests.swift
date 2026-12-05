import Foundation
import SwiftUI
import Testing
@testable import Pulse

#if os(macOS)
import AppKit
#endif

/// Target을 주어로 재생하는 문법(`target.play`)과 이름 있는 Target, modifier의 시작값 · 외부 Target을 확인합니다.
@MainActor
struct TargetAPITests {
    private var coordinator: PlaybackCoordinator {
        SwiftUITargetRegistry.shared.coordinator
    }

    @Test("target.play { }는 그 Target 슬롯을 가진 재생을 돌려준다")
    func playBuilderOwnsTarget() {
        let target = PulseTarget()

        let playback = target.play {
            AnimateTransition.fade
            Haptic.selection
        }

        #expect(coordinator.owner(of: target.id) === playback)
        #expect(playback.state == .armed)
        #expect(target.isPlaying)
    }

    @Test("target.play(.effect)과 target.play(.transition)은 Preset을 재생하고 재생 정책을 넘긴다")
    func playPresets() {
        let target = PulseTarget()

        let effect = target.play(.float, playCount: .infinite)
        #expect(coordinator.owner(of: target.id) === effect)

        let transition = target.play(.slide.reversed)
        #expect(effect.state == .cancelled)
        #expect(coordinator.owner(of: target.id) === transition)
    }

    @Test("interruption: .ignore로 재생하면 재생 중인 Target의 재생을 그대로 돌려준다")
    func playIgnoresWhilePlaying() {
        let target = PulseTarget()
        let first = target.play(.pop)

        let second = target.play(.bounce, interruption: .ignore)

        #expect(second === first)
    }

    @Test("variables를 넘기면 Variable을 숫자로 바꿔 재생한다")
    func playResolvesVariables() {
        let target = PulseTarget()
        let motion = Motion(properties: [.scale(from: 1, to: .variable("s"))], easing: .bezier(.out), duration: 0.1)

        let resolved = target.play(variables: ["s": 1.2]) { motion }
        #expect(resolved.state == .armed)
    }

    @Test("PulseTarget(이름)은 그 이름의 TargetID를 갖고 표시 방식을 따른다")
    func namedTarget() {
        let visible = PulseTarget("hero-card")
        let hidden = PulseTarget("hero-card-2", .hidden)

        #expect(visible.id == TargetID("hero-card"))
        #expect(visible.values == MotionValues())
        #expect(hidden.values == MotionValues(opacity: 0))
    }

    @Test("나타날 때 재생하는 modifier의 시작값은 첫 Motion의 시작값이다")
    func startValuesFromFirstMotion() {
        let content: PulseContent = MotionBuilder.buildFinalResult(
            MotionBuilder.buildBlock(
                MotionBuilder.buildExpression(Haptic.selection),
                MotionBuilder.buildExpression(AnimateTransition.slide),
                MotionBuilder.buildExpression(AnimateEffect.pop)
            )
        )

        #expect(content.startValues == MotionValues(opacity: 0, translateY: 16))
    }

#if os(macOS)
    @Test("pulse(trigger:target:)는 넘긴 Target으로 재생해 밖에서 isPlaying과 cancel을 쓸 수 있다")
    func triggerWithExternalTarget() throws {
        let external = PulseTarget()
        let before = SwiftUITargetRegistry.shared.mountedTargetIDs
        let host = NSHostingView(rootView: AnyView(ExternalTargetFixture(trigger: 0, target: external)))
        host.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
        host.settleSwiftUI()

        #expect(SwiftUITargetRegistry.shared.mountedTargetIDs.subtracting(before) == [external.id])
        #expect(!external.isPlaying)

        host.rootView = AnyView(ExternalTargetFixture(trigger: 1, target: external))
        host.settleSwiftUI()

        #expect(external.isPlaying)
        external.cancel()
        #expect(!external.isPlaying)
    }
#endif
}

@MainActor
private struct ExternalTargetFixture: View {
    let trigger: Int
    let target: PulseTarget

    var body: some View {
        Color.clear
            .pulse(trigger: trigger, target: target) {
                AnimateEffect.pop
            }
    }
}
