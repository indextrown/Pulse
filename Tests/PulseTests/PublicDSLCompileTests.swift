import Pulse
import SwiftUI
import Testing

/// 공개 모듈만 가져온 상태에서 README와 Demo의 DSL 문법을 컴파일합니다.
struct PublicDSLCompileTests {
    @Test("공개 DSL은 내부 심볼 없이 컴파일된다")
    @MainActor
    func publicDSLCompilesWithoutTestableImport() {
        let cardTarget = PulseTarget("card")
        let titleTarget = PulseTarget(id: TargetID("title"))
        let actionTarget = PulseTarget()
        let entrance = Motion(
            properties: [
                .opacity(from: 0, to: 1),
                .translateY(from: 16, to: 0),
            ],
            easing: .bezier(.out),
            duration: 0.25
        )

        let cardPulse = Pulse(target: cardTarget) {
            entrance
            AnimateTransition.scale
        }
        let titlePulse = Pulse(target: titleTarget) {
            AnimateTransition.fade
        }
        let actionPulse = Pulse(target: actionTarget) {
            Motion(
                properties: [.scale(from: 0.9, to: 1)],
                easing: .spring(.basic)
            )
        }
        let timeline = Timeline {
            serial {
                titlePulse

                parallel {
                    cardPulse
                    actionPulse
                }

                stagger(interval: 0.08) {
                    Pulse(target: TargetID("first")) {
                        AnimateTransition.slide
                    }
                    Pulse(target: TargetID("second")) {
                        AnimateTransition.slide
                    }
                }
            }
        }

        let idPulse = Pulse(target: cardTarget.id) {
            Motion(
                properties: [.opacity(from: 0, to: 1)],
                easing: .spring(.quick)
            )
        }

        let playBoundPulse: @MainActor () -> Void = {
            cardPulse.play()
        }
        let playTimeline: @MainActor () -> Void = {
            let playback: PulsePlayback = timeline.play()
            playback.pause()
            playback.seek(to: 0.5)
            playback.resume()
            if playback.state == .running, playback.progress < 1 {
                playback.cancel()
            }
        }
        let playIDPulse: @MainActor () -> Void = {
            idPulse.play()
        }

        // README의 빌더 안 if · for 예문이에요.
        let likeCount = 0
        let isFirstLike = true
        let likeView = Text("like").pulse(trigger: likeCount) {
            Motion(.scale(from: 1, to: 1.4), easing: .bezier(.out), duration: 0.3)
            if isFirstLike {
                Haptic.impact(.light)
            }
            Motion(.scale(from: 1.4, to: 1), easing: .spring(.large))
        }
        let rowTargets = [PulseTarget(), PulseTarget()]
        let badgeTarget = PulseTarget(.hidden)
        let showsBadge = false
        let listTimeline = Timeline {
            stagger(interval: 0.05) {
                for rowTarget in rowTargets {
                    Pulse(target: rowTarget) { AnimateTransition.slide }
                }
            }
            if showsBadge {
                Pulse(target: badgeTarget) { AnimateEffect.pop }
            }
        }

        // README의 Haptic만 담은 예문이에요.
        let saveCount = 0
        let saveView = Text("저장").pulse(trigger: saveCount) {
            Haptic.success
        }

        _ = PublicTargetFixture()
        _ = likeView
        _ = saveView
        _ = playBoundPulse
        _ = playTimeline
        _ = playIDPulse

        #expect(cardPulse.target == TargetID("card"))
        #expect(timeline.nodes.count == 1)
        #expect(listTimeline.nodes == [.stagger(interval: 0.05, rowTargets.map { .pulse(Pulse(target: $0) { AnimateTransition.slide }) })])
    }
}

@MainActor
private struct PublicTargetFixture: View {
    @PulseTarget private var managedTarget
    @PulseTarget(.hidden) private var hiddenTarget
    @State private var explicitTarget = PulseTarget("explicit")

    var body: some View {
        VStack {
            Color.clear
                .pulseTarget(managedTarget)

            Color.clear
                .pulseTarget(hiddenTarget)

            Color.clear
                .pulseTarget(explicitTarget)
        }
    }
}
