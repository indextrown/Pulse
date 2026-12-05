import Testing
import PulseCore

/// `Motion`을 Property 나열로 만드는 문법이 배열 init과 같은 값을 만드는지 공개 import로 확인합니다.
struct MotionSyntaxTests {
    @Test("Property를 나열한 Motion은 배열로 만든 Motion과 같다")
    func variadicMatchesArray() {
        let listed = Motion(.scale(from: 1, to: 1.1), easing: .spring(.basic))
        let array = Motion(properties: [.scale(from: 1, to: 1.1)], easing: .spring(.basic))
        #expect(listed == array)
    }

    @Test("여러 Property와 duration · delay도 같은 순서로 보존한다")
    func variadicKeepsOrderAndTiming() {
        let listed = Motion(
            .opacity(from: 0, to: 1),
            .translateY(from: 16, to: 0),
            easing: .bezier(.out),
            duration: 0.3,
            delay: 0.1
        )
        #expect(listed.properties == [.opacity(from: 0, to: 1), .translateY(from: 16, to: 0)])
        #expect(listed.duration == 0.3)
        #expect(listed.delay == 0.1)
    }

    @Test("정수 · 실수 · Variable · Double 변수를 섞은 Property 호출이 컴파일된다")
    func propertyCallsStillCompile() {
        let d = 2.0
        let motion = Motion(
            .scale(from: 1, to: 2),
            .scale(from: 1, to: 1.1),
            .scale(from: 1, to: .variable("x")),
            .scale(from: d, to: .variable("x")),
            easing: .spring(.basic)
        )
        #expect(motion.properties.count == 4)
        #expect(motion.variableNames == ["x"])
    }
}
