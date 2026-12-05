import Pulse
import SwiftUI
import Testing

/// SwiftUI 어댑터의 빌더 자리에서 if · for · switch를 쓴 공개 문법이 컴파일되는지 공개 import로 확인합니다.
///
/// 이 파일이 컴파일되지 않으면 TimelineBuilder나 MotionBuilder의 제어문 메서드가 빠진 거예요.
@MainActor
struct BuilderControlFlowCompileTests {
    @Test("modifier · Target 재생 · Transition · Timeline의 빌더 자리에서 제어문이 컴파일된다")
    func controlFlowCompilesInAdapterBuilders() {
        let card = PulseTarget()
        let rows = [PulseTarget(), PulseTarget(), PulseTarget()]
        let emphasize = true
        let tick = 0

        let views: [AnyView] = [
            AnyView(
                Text("trigger")
                    .pulse(trigger: tick) {
                        if emphasize {
                            AnimateEffect.pop
                        } else {
                            AnimateEffect.bounce
                        }
                    }
            ),
            AnyView(
                Text("appear")
                    .pulseOnAppear(target: card) {
                        for offset in [12.0, 6.0] {
                            Motion(.translateY(from: offset, to: 0), easing: .spring(.basic))
                        }
                        if emphasize {
                            Haptic.impact(.light)
                        }
                    }
            ),
            AnyView(
                Text("transition")
                    .transition(.pulse {
                        Motion(.opacity(from: 0, to: 1), easing: .spring(.medium))
                        if emphasize {
                            Motion(.scale(from: 0.9, to: 1), easing: .spring(.medium))
                        }
                    })
            ),
        ]
        #expect(views.count == 3)

        let builder = card.play {
            if emphasize {
                AnimateEffect.pop
            }
            Haptic.impact(.light)
        }
        builder.cancel()

        let timeline = Timeline {
            stagger(interval: 0.05) {
                for row in rows {
                    Pulse(target: row) { AnimateTransition.fade }
                }
            }
            if emphasize {
                Pulse(target: card) { AnimateEffect.pop }
            }
        }
        #expect(timeline.nodes.count == 2)
    }
}
