# Pulse

Pulse는 애니메이션의 속도감과 반동을 이름으로 관리하는 Swift 라이브러리입니다.

애니메이션을 만들 때마다 곡선과 재생 시간을 새로 정하면 같은 UI도 화면마다 다른 리듬으로 움직입니다. Pulse는 `Easing.spring(.quick)`, `Easing.bezier(.out)`처럼 의도가 드러나는 이징 토큰을 재사용해 움직임의 기준을 유지합니다.

> Pulse는 현재 개발 중입니다. 지금은 이징 토큰, `Motion` 설명 모델, `AnimateTransition` Preset, SwiftUI 순차 재생과 Timeline 재생 API, 재생 핸들 `PulsePlayback`을 제공합니다.

Pulse의 핵심 개념과 장기적인 설계 원칙은 [Core Philosophy](docs/pulse-motion-system-core-philosophy.md)에서 확인할 수 있습니다.

## 요구 사항

| 항목 | 버전 |
| --- | --- |
| Swift | 6.0 이상 |
| iOS | 17.0 이상 |
| macOS | 14.0 이상 |

## 설치하기

Xcode에서 File > Add Package Dependencies...를 선택한 뒤 저장소 주소를 입력하세요.

```text
https://github.com/indextrown/Pulse.git
```

아직 버전 태그가 없으므로 Dependency Rule은 `main` 브랜치로 설정하세요.

`Package.swift`에서 설치하려면 `dependencies`에 Pulse를 추가하세요.

```swift
dependencies: [
    .package(
        url: "https://github.com/indextrown/Pulse.git",
        branch: "main"
    )
]
```

사용할 target에는 `Pulse` product를 연결하세요.

```swift
.target(
    name: "YourTarget",
    dependencies: [
        .product(name: "Pulse", package: "Pulse")
    ]
)
```

`import Pulse` 한 줄이면 됩니다. Pulse는 내부에서 플랫폼 독립 코어 모듈 `PulseCore`(이징 · Motion · 시간표 · 재생 상태)와 SwiftUI 연결 코드로 나뉘어 있고, `Pulse`가 `PulseCore`를 함께 내보냅니다.

## 첫 애니메이션 만들기

Spring 토큰은 기본 재생 시간을 갖고 있어 `duration`을 지정하지 않아도 됩니다. 아래 예제에서는 `.quick`의 기본 재생 시간이 사용됩니다.

```swift
import SwiftUI
import Pulse

struct PulseExample: View {
    @State private var isExpanded = false

    var body: some View {
        VStack(spacing: 24) {
            RoundedRectangle(cornerRadius: 16)
                .fill(.blue)
                .frame(
                    width: isExpanded ? 240 : 120,
                    height: 48
                )
                .animation(
                    Easing.spring(.quick).swiftUIAnimation(),
                    value: isExpanded
                )

            Button("Animate") {
                isExpanded.toggle()
            }
        }
    }
}
```

버튼을 누르면 사각형이 `.spring(.quick)`의 움직임으로 넓어지거나 줄어듭니다.

Bezier 토큰은 재생 시간을 갖고 있지 않습니다. `swiftUIAnimation(duration:)`에 `duration`을 반드시 전달하세요.

```swift
.animation(
    Easing.bezier(.out).swiftUIAnimation(duration: 0.6),
    value: isExpanded
)
```

## 이징 토큰 선택하기

### Bezier

Bezier 토큰은 정해진 재생 시간 안에서 초반·중반·후반의 속도감을 곡선으로 정합니다. 반동보다 가속과 감속의 느낌을 조절할 때 사용하세요.

| 토큰 | 설명 |
| --- | --- |
| `ease` | 균형 있게 가속하고 감속합니다. |
| `out` | 빠르게 출발하고 부드럽게 멈춥니다. |
| `expo` | 초반에 빠르게 도달하고 긴 감속을 남깁니다. |
| `back` | 목적지를 살짝 지나친 뒤 되돌아옵니다. |

### Spring

Spring 토큰은 누르거나 놓을 때의 반응을 표현합니다. 각 토큰은 기본 재생 시간을 갖고, 필요한 경우 반동을 더합니다.

| 토큰 | 기본 재생 시간 | 설명 |
| --- | ---: | --- |
| `quick` | 0.25초 | 가장 빠르고 직접적으로 반응합니다. |
| `basic` | 0.50초 | 일반적인 상태 변화에 자연스럽게 반응합니다. |
| `small` | 0.38초 | 작은 변화에 빠르게 반응합니다. |
| `medium` | 0.35초 | 빠른 움직임에 약한 반동을 더합니다. |
| `large` | 0.55초 | 큰 움직임에 분명한 반동을 더합니다. |
| `slow` | 1.10초 | 반동 없이 천천히 정착합니다. |

Spring 토큰의 기본 재생 시간을 바꾸려면 `duration`을 직접 전달하세요.

```swift
Easing.spring(.large).swiftUIAnimation(duration: 0.7)
```

## `Motion`으로 변화 설명하기

`Motion`은 바뀔 속성, 이징, 재생 시간, 지연 시간을 묶은 설명 값입니다. `Motion`은 어떤 UI에 적용할지를 직접 갖지 않으며, 움직임을 직접 재생하지도 않습니다.

```swift
let entrance = Motion(
    properties: [
        .opacity(from: 0, to: 1),
        .translateY(from: 16, to: 0)
    ],
    easing: .spring(.basic),
    delay: 0.1
)
```

SwiftUI에서는 `Motion`에 담긴 이징과 재생 시간을 `Animation`으로 변환해 사용합니다.

```swift
withAnimation(entrance.swiftUIAnimation.delay(entrance.delay)) {
    isVisible = true
}
```

`MotionValues`는 `motionValues(_:)`로 SwiftUI View에 직접 적용할 수 있습니다. 이 API는 Renderer를 직접 구성할 때 사용하는 저수준 API입니다.

`MotionValues`는 `MotionProperty`의 시작값과 끝값을 플랫폼과 독립적인 상태값으로 해석합니다. Motion에 없는 Property는 기존 값을 유지합니다.

```swift
var values = MotionValues()

values.applyStartValues(of: entrance)
values.applyEndValues(of: entrance)

RoundedRectangle(cornerRadius: 16)
    .motionValues(values)
```

## SwiftUI에서 Pulse 재생하기

`PulseTarget`은 View가 아닙니다. Pulse와 실제 View를 연결하는 상태 핸들입니다. `pulseTarget(_:)` modifier는 재생 중에 화면이 갱신될 때마다 Pulse 시간표에서 값을 계산해 View의 투명도, 크기, 위치에 적용합니다. 재생 중이 아니면 마지막으로 그린 값을 유지합니다.

기본 사용법은 `@PulseTarget`입니다. Pulse가 Target의 SwiftUI 생명주기를 관리합니다.

```swift
struct HeroCardExample: View {
    @PulseTarget private var heroCardTarget

    private let entrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .translateY(from: 16, to: 0)
        ],
        easing: .spring(.basic)
    )

    var body: some View {
        VStack(spacing: 24) {
            RoundedRectangle(cornerRadius: 16)
                .fill(.blue)
                .frame(width: 220, height: 120)
                .pulseTarget(heroCardTarget)

            Button("Replay") {
                Pulse(target: heroCardTarget) {
                    entrance
                }
                .play()
            }
        }
    }
}
```

화면 진입 Motion처럼 첫 재생과 함께 View가 나타나야 한다면 `.hidden`으로 선언하세요.
Target은 재생 전까지 투명하게 유지되고, Scale과 위치 같은 실제 시작값은 Motion에서
가져옵니다. 첫 Motion은 Opacity를 `0`에서 표시 값으로 바꿔야 합니다.

```swift
@PulseTarget(.hidden)
private var heroCardTarget
```

`@PulseTarget`은 이미 보이는 View의 상태 변화에, `@PulseTarget(.hidden)`은 화면 진입과
등장 Motion에 사용합니다.

Target 생명주기를 코드에 직접 드러내고 싶다면 `@State`로 같은 핸들을 보관할 수 있습니다.

```swift
@State private var heroCardTarget = PulseTarget()
```

선언 이후의 코드는 같습니다.

```swift
HeroCard()
    .pulseTarget(heroCardTarget)

Button("Replay") {
    Pulse(target: heroCardTarget) {
        entrance
        settle
    }
    .play()
}
```

자동 식별자 대신 안정적인 이름이 필요하면 문자열을 전달하세요. Pulse가 문자열을 `TargetID`로 바꿉니다.

```swift
@State private var heroCardTarget = PulseTarget(
    id: "hero-card"
)
```

```swift
@PulseTarget(id: "hero-card")
private var heroCardTarget
```

같은 Target에 다시 `play()`하면 새 재생이 그 Target을 가져가고 첫 Motion의 시작값부터 실행합니다. 이전 재생은 다음 프레임부터 그 Target을 그리지 않습니다. 재생을 멈추려면 `heroCardTarget.cancel()`을 호출하세요. 그 Target만 재생에서 빠지고, 마지막으로 그린 값을 유지합니다. 재생 중인지는 `heroCardTarget.isPlaying`으로 확인할 수 있습니다.

## 재생 핸들 `PulsePlayback` 다루기

`Pulse`와 `Timeline`의 `play()`는 재생 핸들 `PulsePlayback`을 돌려줍니다. 돌려받은 값을 쓰지 않아도 경고가 나지 않으므로, 멈추거나 옮길 필요가 없으면 무시해도 됩니다.

```swift
@State private var playback: PulsePlayback?

Button("Play") {
    playback = Timeline {
        serial {
            Pulse(target: titleTarget) { titleEntrance }
            Pulse(target: cardTarget) { cardEntrance }
        }
    }
    .play()
}

Button("Pause") { playback?.pause() }
Button("Resume") { playback?.resume() }
Button("Half") { playback?.seek(to: 0.5) }
Button("Cancel") { playback?.cancel() }
```

| 멤버 | 동작 |
| --- | --- |
| `state` | `.armed`(시작 전), `.running`, `.paused`, `.finished`, `.cancelled` 중 하나입니다. |
| `progress` | 시간표 길이 대비 진행도입니다. `0...1`입니다. |
| `pause()` · `resume()` | 멈췄다가 멈춘 곳에서 다시 재생합니다. 멈춘 동안의 시간은 더하지 않습니다. |
| `seek(to:)` | 진행도 위치(`0...1`)로 옮깁니다. 시작 전에 부르면 재생이 시작될 때 그 위치에서 출발합니다. |
| `cancel()` | 재생을 취소합니다. 각 Target은 마지막으로 그린 값을 유지합니다. |

`play()`를 부른 즉시 시간이 흐르지는 않습니다. 재생은 `.armed`로 시작해 각 Target의 시작값을 그리고, 그때 화면에 있는 모든 Target이 시작 상태로 그려진 뒤 화면 갱신이 안정된 프레임에서 `.running`이 됩니다. 원점은 실제로 그려진 프레임으로 정하므로, 화면 진입 중에도 애니메이션은 처음부터 재생됩니다. 자세한 규칙은 [Timeline 최초 진입 애니메이션 동기화](docs/timeline-initial-playback-troubleshooting.md)를 참고하세요.

이전 버전의 `PulsePlayer`는 없어졌습니다. 재생 상태가 필요하면 `play()`가 돌려주는 `PulsePlayback`을 보관하세요.

## Transition Preset으로 등장 Motion 재사용하기

`AnimateTransition`은 반복해서 사용하는 등장 Motion을 이름으로 제공합니다. Preset은 직접 재생되지 않으며 `Pulse`의 Motion Builder 안에서 하나 이상의 `Motion`으로 풀립니다.

```swift
struct PresetExample: View {
    @PulseTarget(.hidden) private var cardTarget

    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(.blue)
            .frame(width: 220, height: 120)
            .pulseTarget(cardTarget)
            .onAppear {
                Pulse(target: cardTarget) {
                    AnimateTransition.slide
                }
                .play()
            }
    }
}
```

| Preset | 동작 |
| --- | --- |
| `AnimateTransition.fade` | 현재 위치와 크기를 유지하며 나타납니다. |
| `AnimateTransition.scale` | 작은 크기에서 원래 크기로 커지며 나타납니다. |
| `AnimateTransition.slide` | 아래쪽에서 원래 위치로 이동하며 나타납니다. |

현재 Transition Preset은 등장 동작만 제공합니다. 재생이 끝나면 Target은 표시된 최종 상태를 유지합니다.

## `Pulse`의 재생 시간 해석하기

`Pulse`는 하나의 `TargetID`와 순서가 있는 Motion 목록을 묶습니다. `makeSchedule()`은 각 Motion의 Delay와 실제 재생 시간을 계산해 순차 시간표를 만듭니다.

```swift
let pulse = Pulse(
    target: TargetID("hero-card"),
    motions: [entrance, settle]
)

let schedule = try pulse.makeSchedule()
```

`TargetID`로 만든 Pulse도 `play()`로 재생할 수 있습니다. 같은 ID로 `.pulseTarget(_:)`에 연결된 View가 있으면 그 View에 그립니다. 예를 들어 `PulseTarget(id: "hero-card")`로 연결한 View는 `Pulse(target: TargetID("hero-card")) { ... }.play()`로도 재생됩니다. 같은 ID로 연결된 View가 여러 개면 모두 같은 값으로 그립니다.

Spring Motion은 별도 `duration`이 없을 때 해당 Token의 기본 시간을 사용합니다. Motion의 `delay`는 앞 Motion이 끝난 뒤 적용합니다. Property가 비어 있거나 Delay가 음수이거나 재생 시간이 0 이하이면 시간표를 만들 때 오류가 발생합니다.

## 여러 Pulse의 시간 관계 계산하기

`Timeline`은 여러 Pulse를 언제 시작할지 설명합니다. 최상위 요소와 `serial`은 앞 요소가 끝난 뒤 다음 요소를 시작하고, `parallel`은 자식 요소를 같은 시점에 시작합니다. `stagger(interval:)`는 선언한 요소의 시작 시점을 일정한 간격으로 늦춥니다.

```swift
let timeline = Timeline {
    serial {
        titlePulse

        parallel {
            cardPulse
            buttonPulse
        }

        stagger(interval: 0.08) {
            firstItemPulse
            secondItemPulse
            thirdItemPulse
        }
    }
}

let schedule = try timeline.makeSchedule()
```

`makeSchedule()`은 중첩된 시간 관계를 각 Motion의 절대 시작·종료 시점으로 바꿉니다. 같은 Target을 제어하는 Motion 구간이 겹치면 오류가 발생합니다. 앞 Motion의 종료 시점과 다음 Motion의 시작 시점이 같으면 정상적인 연속 실행으로 처리합니다.

SwiftUI에서 Timeline을 직접 재생하려면 각 Pulse를 화면에 마운트된 Target(`PulseTarget` 또는 같은 `TargetID`를 쓰는 View)과 연결하고 `play()`를 호출하세요. 별도의 Player나 SwiftUI 상태 객체는 필요하지 않습니다.

```swift
Timeline {
    serial {
        Pulse(target: titleTarget) {
            titleEntrance
        }

        parallel {
            Pulse(target: cardTarget) {
                cardEntrance
            }

            Pulse(target: buttonTarget) {
                buttonEntrance
            }
        }
    }
}
.play()
```

같은 Target이 포함된 Timeline을 다시 재생하면 새 재생이 그 Target들을 가져가고 새 시간표를 처음부터 실행합니다. `PulseTarget.cancel()`을 호출하면 해당 Target만 재생에서 빠지며 다른 Target은 계속 재생합니다. `play()`가 돌려준 `PulsePlayback`의 `cancel()`은 Timeline 전체를 멈춥니다.

Timeline 안의 Pulse도 `TargetID`로 만들 수 있습니다. 같은 ID로 연결된 View가 있으면 재생됩니다.

## 데모에서 움직임 비교하기

[`Demo/PulseDemo/PulseDemo.xcodeproj`](Demo/PulseDemo/PulseDemo.xcodeproj)를 Xcode에서 열고 `PulseDemo` scheme을 실행하세요.

데모에서는 같은 상태 변화에 이징 토큰을 바꾸어 적용하고 움직임을 직접 비교할 수 있습니다.

- 모든 이징 토큰을 한눈에 보여주는 카탈로그
- 같은 왕복 움직임에 Bezier 토큰을 적용한 예제
- 같은 상태 변화에 Spring 토큰을 적용한 예제
- `@State + PulseTarget()`과 `@PulseTarget`에 같은 Pulse를 재생하는 예제
- `@PulseTarget`과 `@PulseTarget(.hidden)`의 시작 상태를 비교하는 예제
- 직접 작성한 Motion과 `AnimateTransition` Preset을 비교하는 예제
- Serial, Parallel, Stagger를 실제 여러 Target에 재생하는 Timeline 예제
- 완료 화면의 요소를 단계적으로 보여주는 실전 Timeline 예제
- Push, Zoom 전환, Sheet, Tab 전환, 조건부 삽입에서 같은 Timeline의 첫 진입을 확인하는 Core v3 Spike 화면

## 현재 구현 범위

| 기능 | 상태 |
| --- | --- |
| Bezier와 Spring 토큰 | 지원 |
| `Motion` 설명 모델 | 지원 |
| `MotionValues` 상태 해석 | 지원 |
| `Pulse` 및 순차 시간표 해석 | 지원 |
| SwiftUI `Animation` 변환 | 지원 |
| SwiftUI `MotionValues` 적용 | 지원 |
| SwiftUI `Motion` 순차 재생과 취소 | 지원 |
| `@PulseTarget`의 표시·숨김 시작 상태와 명시적 Target 선언 | 지원 |
| Motion Builder와 직접 `play()` | 지원 |
| `AnimateTransition.fade`, `.scale`, `.slide` | 지원 |
| Timeline Serial, Parallel, Stagger 시간표 | 지원 |
| Timeline SwiftUI 재생과 Target별 취소 | 지원 |
| 재생 핸들 `PulsePlayback`(pause, resume, seek, progress, cancel) | 지원 |
| `AnimateEffect`, 햅틱 | 예정 |

## 테스트 실행하기

저장소 루트에서 테스트를 실행하세요.

```bash
swift test
```

`PulseCore`가 UI 프레임워크를 가져오지 않는지, `Sources/`에 지운 최초 진입 우회 코드(`CADisplayLink`, `Task.sleep` 등)가 다시 들어오지 않았는지는 스크립트로 확인합니다.

```bash
sh Scripts/check-core-imports.sh
```

## 관련 문서

- [Core Philosophy](docs/pulse-motion-system-core-philosophy.md): Pulse의 핵심 개념과 설계 원칙입니다.
- [Timeline 최초 진입 애니메이션 동기화](docs/timeline-initial-playback-troubleshooting.md): 재생 시작 시각을 정하는 원점 규칙과 알려진 한계입니다.
- [Core v3 다시 짓기 테크 스펙](docs/01_core-v3-rebuild/tech-spec.md): 지금 재생 코어의 요구사항, 결정, 검증 기록입니다.
- [SpikeTools](Demo/PulseDemo/SpikeTools/README.md): 데모 Spike 화면을 녹화해 프레임마다 읽는 방법입니다.
