import Testing
@testable import PulseCore

/// Timeline 빌더 안의 for · if · switch · `if #available`이 손으로 나열한 Timeline과 같은 요소를 만드는지 봅니다.
struct TimelineBuilderControlFlowTests {
    private enum Badge {
        case none
        case dot
        case count
    }

    @Test("for는 반복마다 나온 Pulse를 선언 순서대로 펼친다")
    func forLoopFlattensPulsesInOrder() {
        let names = ["a", "b", "c"]

        let built = Timeline {
            pulse("title")
            for name in names {
                pulse(name)
            }
        }

        #expect(built == Timeline(nodes: [node("title"), node("a"), node("b"), node("c")]))
    }

    @Test("serial · parallel · stagger 안에서도 for를 쓸 수 있다")
    func forLoopWorksInsideEveryGroup() {
        let names = ["a", "b"]

        let built = Timeline {
            serial {
                for name in names { pulse(name) }
            }
            parallel {
                for name in names { pulse(name) }
            }
            stagger(interval: 0.05) {
                for name in names { pulse(name) }
            }
        }

        let children = [node("a"), node("b")]
        #expect(built == Timeline(nodes: [
            .serial(children),
            .parallel(children),
            .stagger(interval: 0.05, children),
        ]))
    }

    @Test("for의 where와 enumerated, 반복 안의 묶음도 그대로 펼친다")
    func forLoopSupportsWhereEnumeratedAndNestedGroups() {
        let names = ["a", "skip", "b"]

        let built = Timeline {
            for (index, name) in names.enumerated() where name != "skip" {
                serial {
                    pulse(name)
                    pulse("\(name)-\(index)")
                }
            }
        }

        #expect(built == Timeline(nodes: [
            .serial([node("a"), node("a-0")]),
            .serial([node("b"), node("b-2")]),
        ]))
    }

    @Test("if는 참일 때만 요소를 넣고 거짓이면 아무것도 넣지 않는다")
    func ifIncludesElementOnlyWhenTrue() {
        func build(showBadge: Bool) -> Timeline {
            Timeline {
                pulse("card")
                if showBadge {
                    pulse("badge")
                }
            }
        }

        #expect(build(showBadge: true) == Timeline(nodes: [node("card"), node("badge")]))
        #expect(build(showBadge: false) == Timeline(nodes: [node("card")]))
    }

    @Test("if-else와 switch는 참인 가지의 요소만 넣는다")
    func ifElseAndSwitchIncludeChosenBranch() {
        func build(compact: Bool, badge: Badge) -> Timeline {
            Timeline {
                if compact {
                    pulse("compact")
                } else {
                    pulse("regular")
                }
                switch badge {
                case .none:
                    pulse("plain")
                case .dot:
                    pulse("dot")
                case .count:
                    pulse("count")
                    pulse("number")
                }
            }
        }

        #expect(build(compact: true, badge: .none) == Timeline(nodes: [node("compact"), node("plain")]))
        #expect(build(compact: false, badge: .dot) == Timeline(nodes: [node("regular"), node("dot")]))
        #expect(build(compact: false, badge: .count) == Timeline(nodes: [node("regular"), node("count"), node("number")]))
    }

    @Test("if #available은 쓸 수 있는 가지의 요소를 넣는다")
    func availabilityCheckIncludesAvailableBranch() {
        let built = Timeline {
            if #available(iOS 18, macOS 15, *) {
                pulse("new")
            } else {
                pulse("old")
            }
        }

        let expected: TimelineNode
        if #available(iOS 18, macOS 15, *) {
            expected = node("new")
        } else {
            expected = node("old")
        }
        #expect(built == Timeline(nodes: [expected]))
    }

    @Test("stagger 안의 거짓인 if는 간격 자리를 차지하지 않는다")
    func falseIfDoesNotTakeStaggerSlot() throws {
        let showMiddle = false

        let schedule = try Timeline {
            stagger(interval: 0.1) {
                pulse("first")
                if showMiddle {
                    pulse("middle")
                }
                pulse("last")
            }
        }
        .makeSchedule()

        #expect(schedule.motions.count == 2)
        #expect(zip(schedule.motions.map(\.startTime), [0, 0.1]).allSatisfy { abs($0 - $1) < 0.000_001 })
    }

    private func pulse(_ target: String) -> Pulse {
        Pulse(
            target: TargetID(target),
            motions: [Motion(properties: [.opacity(from: 0, to: 1)], easing: .bezier(.ease), duration: 0.2)]
        )
    }

    private func node(_ target: String) -> TimelineNode {
        .pulse(pulse(target))
    }
}
