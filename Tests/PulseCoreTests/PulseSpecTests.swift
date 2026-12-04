import Foundation
import Testing
@testable import PulseCore

/// Pulse Spec(JSON)으로 Pulse와 Timeline을 쓰고 읽는지 확인합니다.
struct PulseSpecTests {
    @Test("Core Philosophy 문서의 예제 JSON을 Pulse로 읽는다")
    func decodesPhilosophyExample() throws {
        let json = """
        {
          "schemaVersion": 1,
          "type": "pulse",
          "target": "popup-card",
          "playCount": 1,
          "direction": "normal",
          "motions": [
            {
              "easing": "spring.quick",
              "properties": {
                "translateY": { "from": 20, "to": 0 },
                "opacity": { "from": 0, "to": 1 }
              }
            }
          ]
        }
        """

        let spec = try PulseSpec(json: Data(json.utf8))

        #expect(spec == .pulse(Pulse(target: TargetID("popup-card")) {
            Motion(properties: [.opacity(from: 0, to: 1), .translateY(from: 20, to: 0)], easing: .spring(.quick))
        }))
    }

    @Test("모든 설정을 쓴 Pulse는 JSON으로 썼다가 읽으면 같은 값이다")
    func pulseRoundTrips() throws {
        let pulse = Pulse(target: TargetID("like"), playCount: .infinite, direction: .alternate, interruption: .ignore) {
            Haptic.selection
            Motion(properties: [.scale(from: 1, to: .variable("selectedScale")), .rotation(from: -4, to: 4)], easing: .bezier(.back), duration: 0.3, delay: 0.05)
            Haptic.impact(.heavy)
            AnimateEffect.shiver
        }

        let data = try PulseSpec.pulse(pulse).jsonData()

        #expect(try PulseSpec(json: data) == .pulse(pulse))
    }

    @Test("중첩한 Timeline은 JSON으로 썼다가 읽으면 같은 값이다")
    func timelineRoundTrips() throws {
        let card = Pulse(target: TargetID("card")) { AnimateTransition.slide }
        let title = Pulse(target: TargetID("title")) { AnimateTransition.fade }
        let items = (0..<3).map { index in
            Pulse(target: TargetID("item-\(index)")) { AnimateTransition.scale }
        }
        let timeline = Timeline {
            serial {
                title
                parallel {
                    card
                }
                stagger(interval: 0.08) {
                    items[0]
                    items[1]
                    items[2]
                }
            }
        }

        let data = try PulseSpec.timeline(timeline).jsonData(prettyPrinted: false)

        #expect(try PulseSpec(json: data) == .timeline(timeline))
    }

    @Test("Variable은 variable 키를 가진 객체로, 숫자는 숫자로 쓴다")
    func encodesValues() throws {
        let pulse = Pulse(target: TargetID("t")) {
            Motion(properties: [.scale(from: 1, to: .variable("s"))], easing: .spring(.basic))
        }

        let json = String(decoding: try PulseSpec.pulse(pulse).jsonData(prettyPrinted: false), as: UTF8.self)

        #expect(json.contains(#""scale":{"from":1,"to":{"variable":"s"}}"#))
        #expect(json.contains(#""easing":"spring.basic""#))
        #expect(json.contains(#""schemaVersion":1"#))
        #expect(!json.contains("delay"))
        #expect(!json.contains("haptics"))
    }

    @Test("생략한 설정은 기본값으로 읽는다")
    func decodesDefaults() throws {
        let json = #"{"schemaVersion":1,"type":"pulse","target":"t","motions":[{"easing":"bezier.out","duration":0.2,"properties":{"opacity":{"from":0,"to":1}}}]}"#

        guard case .pulse(let pulse) = try PulseSpec(json: Data(json.utf8)) else {
            Issue.record("Pulse가 아니에요")
            return
        }

        #expect(pulse.playCount == 1)
        #expect(pulse.direction == .normal)
        #expect(pulse.interruption == .replace)
        #expect(pulse.haptics.isEmpty)
        #expect(pulse.motions[0].delay == 0)
    }

    @Test("다른 schemaVersion, 모르는 Easing, 모르는 Haptic은 읽지 않는다")
    func rejectsInvalidSpecs() {
        let invalid = [
            #"{"schemaVersion":2,"type":"pulse","target":"t","motions":[]}"#,
            #"{"schemaVersion":1,"type":"pulse","target":"t","motions":[{"easing":"spring.bouncy","properties":{}}]}"#,
            #"{"schemaVersion":1,"type":"pulse","target":"t","motions":[],"haptics":[{"haptic":"buzz","afterMotionCount":0}]}"#,
            #"{"schemaVersion":1,"type":"pulse","target":"t","playCount":"forever","motions":[]}"#
        ]

        for json in invalid {
            #expect(throws: DecodingError.self) {
                try PulseSpec(json: Data(json.utf8))
            }
        }
    }

    @Test("한 Motion에 같은 종류의 Property가 두 번 있으면 쓰지 않는다")
    func rejectsDuplicateProperty() {
        let pulse = Pulse(target: TargetID("t"), motions: [
            Motion(properties: [.opacity(from: 0, to: 1), .opacity(from: 1, to: 0)], easing: .bezier(.ease), duration: 0.1)
        ])

        #expect(throws: EncodingError.self) {
            try PulseSpec.pulse(pulse).jsonData()
        }
    }

    @Test("읽은 Pulse는 Swift로 만든 Pulse와 같은 시간표를 만든다")
    func decodedPulseSchedulesLikeSwift() throws {
        let pulse = Pulse(target: TargetID("t")) {
            AnimateTransition.slide
            AnimateEffect.bounce
        }

        let decoded = try PulseSpec(json: PulseSpec.pulse(pulse).jsonData())

        guard case .pulse(let decodedPulse) = decoded else {
            Issue.record("Pulse가 아니에요")
            return
        }
        #expect(try decodedPulse.makeSchedule() == pulse.makeSchedule())
    }
}
