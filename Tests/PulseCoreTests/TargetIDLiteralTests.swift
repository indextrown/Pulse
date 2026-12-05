import Testing
import Foundation
import PulseCore

/// `TargetID` 자리에 문자열 리터럴을 바로 쓸 수 있는지 공개 import로 확인합니다.
struct TargetIDLiteralTests {
    @Test("문자열 리터럴은 같은 rawValue의 TargetID가 된다")
    func literalMatchesInit() {
        let id: TargetID = "hero-card"
        #expect(id == TargetID("hero-card"))
        #expect(id.rawValue == "hero-card")
    }

    @Test("Pulse(target:)에 문자열을 바로 넘긴다")
    func pulseTargetLiteral() {
        let pulse = Pulse(target: "hero-card") {
            AnimateEffect.pop
        }
        #expect(pulse.target == TargetID("hero-card"))
    }

    @Test("Spec JSON의 target 문자열과 리터럴이 같은 TargetID다")
    func specTargetMatchesLiteral() throws {
        let json = #"{"schemaVersion":1,"type":"pulse","target":"hero-card","motions":[{"easing":"bezier.out","duration":0.2,"properties":{"opacity":{"from":0,"to":1}}}]}"#
        guard case .pulse(let pulse) = try PulseSpec(json: Data(json.utf8)) else {
            Issue.record("Pulse Spec이 아니에요")
            return
        }
        #expect(pulse.target == "hero-card")
    }
}
