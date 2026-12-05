import Pulse
import SwiftUI
import Testing

/// 이미 SwiftUI 관례와 같은 공개 문법이 그대로인지 공개 import로 컴파일해 확인합니다.
///
/// 0.3.0에서 손대지 않기로 한 시그니처의 회귀 방지 검사예요. 이 파일이 컴파일되지 않으면
/// `trigger:` 라벨, Preset의 leading-dot 호출, Transition 확장 중 하나가 바뀐 거예요.
@MainActor
struct SwiftUIConventionTests {
    @Test("modifier · Transition · Target 재생 문법이 SwiftUI 관례 모양 그대로 컴파일된다")
    func conventionsCompile() {
        let card = PulseTarget()
        let bell = PulseTarget(.hidden)
        let tick = 0

        let views: [AnyView] = [
            AnyView(
                Text("trigger")
                    .pulse(trigger: tick) {
                        AnimateEffect.pop
                    }
            ),
            AnyView(
                Text("trigger options")
                    .pulse(.hidden, trigger: tick, playsOnAppear: true, target: bell) {
                        Motion(.opacity(from: 0, to: 1), easing: .spring(.basic))
                        Haptic.impact(.light)
                    }
            ),
            AnyView(
                Text("appear")
                    .pulseOnAppear(target: card) {
                        AnimateTransition.slide
                    }
            ),
            AnyView(
                Text("transition")
                    .transition(.pulse(.slide))
            ),
            AnyView(
                Text("asymmetric")
                    .transition(.pulse(insertion: .scale, removal: .fade))
            ),
            AnyView(
                Text("reduce motion")
                    .pulseReduceMotion(.always)
            ),
        ]
        #expect(views.count == 6)

        let effect = card.play(.bounce)
        let transition = card.play(.slide)
        let builder = card.play {
            Motion(.scale(from: 0.9, to: 1), easing: .spring(.medium))
            Haptic.impact(.light)
        }
        effect.cancel()
        transition.cancel()
        builder.cancel()
    }
}
