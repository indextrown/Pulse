import SwiftUI
import Testing
import Pulse

/// `PulseTarget`을 만드는 모든 형태가 공개 import로 컴파일되고 같은 뜻인지 확인합니다.
@MainActor
struct PulseTargetInitTests {
    @Test("이름 없이 만들면 UUID 이름과 Identity 값으로 시작한다")
    func defaultTarget() {
        let first = PulseTarget()
        let second = PulseTarget()
        #expect(first.values == MotionValues())
        #expect(first.id != second.id)
    }

    @Test(".hidden은 투명하게 시작한다")
    func hiddenTarget() {
        #expect(PulseTarget(.hidden).values.opacity == 0)
        #expect(PulseTarget("card", .hidden).values.opacity == 0)
    }

    @Test("이름으로 만든 Target은 같은 이름의 TargetID를 쓴다")
    func namedTarget() {
        #expect(PulseTarget("hero-card").id == TargetID("hero-card"))
        #expect(PulseTarget(id: "hero-card").id == TargetID("hero-card"))
        #expect(PulseTarget(id: TargetID("t")).id == TargetID("t"))
    }

    @Test("초기 값을 넘기면 그 값으로 시작한다")
    func valuesTarget() {
        #expect(PulseTarget(values: MotionValues(scale: 0.8)).values.scale == 0.8)
        let named = PulseTarget(id: "t", values: MotionValues(opacity: 0.5))
        #expect(named.id == TargetID("t"))
        #expect(named.values.opacity == 0.5)
    }

    @Test("프로퍼티 래퍼 선언 네 가지가 컴파일된다")
    func wrapperDeclarations() {
        let fixture = DeclarationFixture()
        #expect(fixture.named.id == TargetID("hero"))
        #expect(fixture.identified.id == TargetID("x"))
        #expect(fixture.plain.id != fixture.hidden.id)
    }
}

@MainActor
private struct DeclarationFixture {
    @PulseTarget var plain
    @PulseTarget(.hidden) var hidden
    @PulseTarget("hero") var named
    @PulseTarget(id: "x") var identified
}
