import Testing
import PulseCore

/// Motion 빌더 안의 if · switch · for · `if #available`이 선언 순서대로 Motion과 Haptic을 모으는지 공개 import로 봅니다.
struct MotionBuilderControlFlowTests {
    private let fade = Motion(.opacity(from: 0, to: 1), easing: .bezier(.out), duration: 0.2)
    private let slide = Motion(.translateX(from: -20, to: 0), easing: .spring(.medium))

    @Test("if-else와 for를 섞으면 Motion · Preset · Haptic이 선언 순서대로 들어간다")
    func ifElseAndForKeepDeclarationOrder() {
        func build(emphasize: Bool) -> Pulse {
            Pulse(target: "card") {
                fade
                if emphasize {
                    AnimateEffect.pop
                } else {
                    slide
                }
                for _ in 0..<2 {
                    Haptic.impact(.light)
                }
            }
        }

        let emphasized = build(emphasize: true)
        #expect(emphasized.motions == [fade] + AnimateEffect.pop.motions)
        #expect(emphasized.haptics == [
            PulseHaptic(.impact(.light), afterMotionCount: 1 + AnimateEffect.pop.motions.count),
            PulseHaptic(.impact(.light), afterMotionCount: 1 + AnimateEffect.pop.motions.count),
        ])

        let plain = build(emphasize: false)
        #expect(plain.motions == [fade, slide])
        #expect(plain.haptics.map(\.afterMotionCount) == [2, 2])
    }

    @Test("거짓인 if는 아무것도 넣지 않고, switch는 고른 가지만 넣는다")
    func optionalAndSwitchIncludeChosenBranch() {
        func build(withHaptic: Bool, style: Int) -> Pulse {
            Pulse(target: "card") {
                switch style {
                case 0:
                    fade
                default:
                    slide
                    fade
                }
                if withHaptic {
                    Haptic.impact(.light)
                }
            }
        }

        #expect(build(withHaptic: false, style: 0).motions == [fade])
        #expect(build(withHaptic: false, style: 0).haptics.isEmpty)
        #expect(build(withHaptic: true, style: 1).motions == [slide, fade])
        #expect(build(withHaptic: true, style: 1).haptics.map(\.afterMotionCount) == [2])
    }

    @Test("for 반복마다 Motion을 이어 붙인다")
    func forLoopAppendsMotions() {
        let offsets: [Double] = [10, 20, 30]

        let pulse = Pulse(target: "card") {
            for offset in offsets {
                Motion(.translateY(from: offset, to: 0), easing: .bezier(.out), duration: 0.1)
            }
        }

        #expect(pulse.motions == offsets.map {
            Motion(.translateY(from: $0, to: 0), easing: .bezier(.out), duration: 0.1)
        })
    }

    @Test("if #available은 쓸 수 있는 가지의 Motion을 넣는다")
    func availabilityCheckIncludesAvailableBranch() {
        let pulse = Pulse(target: "card") {
            if #available(iOS 18, macOS 15, *) {
                fade
            } else {
                slide
            }
        }

        let expected: Motion
        if #available(iOS 18, macOS 15, *) {
            expected = fade
        } else {
            expected = slide
        }
        #expect(pulse.motions == [expected])
    }

    @Test("[Motion]을 받는 빌더에서는 제어문 안의 Haptic도 빠진다")
    func motionArrayResultDropsHapticsInsideControlFlow() {
        @MotionBuilder func build(emphasize: Bool) -> [Motion] {
            if emphasize {
                fade
                Haptic.impact(.light)
            }
            for _ in 0..<2 {
                slide
                Haptic.impact(.light)
            }
        }

        #expect(build(emphasize: true) == [fade, slide, slide])
        #expect(build(emphasize: false) == [slide, slide])
    }
}
