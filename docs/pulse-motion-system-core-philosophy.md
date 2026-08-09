---
title: Pulse Motion System — Core Philosophy
description: Pulse의 구현 방향과 공통 모션 언어를 정의하는 최상위 설계 원칙
---

# Pulse Motion System — Core Philosophy

## 문서의 목적

이 문서는 `Pulse`의 구현 방향을 결정하는 최상위 설계 계약입니다.

개발을 진행하며 API 형태와 내부 구현은 바뀔 수 있습니다. 하지만 이 문서에서 정한 핵심 개념과 각 개념의 책임은 바꾸지 않습니다.

Pulse를 단순한 Swift 애니메이션 편의 라이브러리, SwiftUI 전용 Effect 모음, 물리 시뮬레이션 엔진으로 축소하지 않습니다.

이 문서의 Swift 예제는 Pulse가 도달할 공개 DSL의 방향을 보여주는 의사 코드입니다. 현재 제공하는 API 범위는 [README](../README.md)에서 확인합니다.

## Pulse가 해결하려는 문제

iOS, Android, Web은 애니메이션 API와 파라미터를 다르게 표현합니다. 디자인과 개발이 같은 움직임을 다른 언어로 설명하면 구현과 검수의 기준이 흐려집니다. Pulse는 디자인 의도, 플랫폼 독립적인 모션 표현, 각 플랫폼의 실행 코드, 검수 기준을 하나의 체계로 연결합니다.

```text
Motion 언어
    +
플랫폼 실행 계층
    +
디자인과 QA 도구
```

이 문서를 읽은 개발자는 Pulse의 공개 계층과 책임을 이해하고, 구현이 편하다는 이유로 핵심 언어를 바꾸지 않습니다.

## Pulse란 무엇인가

> **Pulse는 여러 플랫폼에서 같은 언어로 모션을 정의하고, 하나의 Target에 적용할 움직임과 여러 Target의 재생 순서를 구성하는 Motion System입니다.**

Pulse의 목적은 애니메이션 코드를 짧게 만드는 것이 아닙니다. Pulse는 다음을 연결합니다.

- 디자이너가 의도한 움직임
- 플랫폼 독립적인 Motion 표현
- Swift, Kotlin, Web 등 각 플랫폼의 Runtime
- 재사용 가능한 Easing Token과 Preset
- 여러 Target의 실행 순서를 구성하는 Timeline
- Motion 검수와 QA 기준
- 디자인 도구와 플랫폼 코드 사이의 전달 과정

## 핵심 개념 한눈에 보기

Pulse는 하나의 애니메이션을 단계별로 설명합니다. 앞 단계의 값이 뒤 단계의 재료가 됩니다.

```text
Property + Easing + 시간
            ↓
         Motion

Target + Motion들 + 재생 정책
            ↓
          Pulse

Pulse들 + 시간 관계
            ↓
        Timeline → Playback
```

| 개념 | 한 줄 설명 |
| --- | --- |
| Property | 시간에 따라 바뀌는 UI 속성입니다. |
| Easing | 정해진 시간 안에서 값이 얼마나 빠르게 변할지를 정합니다. |
| Motion | Property의 변화, Easing, 재생 시간을 묶은 하나의 변화 구간입니다. |
| Target | Pulse와 플랫폼 UI를 연결하는 식별 가능한 상태 핸들입니다. |
| Pulse | 하나의 Target에서 실행할 Motion들을 묶은 단위입니다. |
| Timeline | 여러 Pulse의 동시·순차·지연 관계를 정합니다. |
| Playback | 실행 중인 Pulse 또는 Timeline을 제어합니다. |

## 핵심 철학

### Motion은 코드가 아니라 언어입니다

`withAnimation(...)`, `UIViewPropertyAnimator(...)`, `CAAnimation(...)`은 플랫폼별 구현 세부사항입니다. Pulse는 그보다 높은 수준에서 움직임을 설명합니다.

```text
어떤 Target이
어떤 Property를
어떤 값에서 어떤 값으로
어떤 Easing을 따라
어떤 순서와 시간 관계로 변화하는가
```

동일한 Pulse 정의는 각 플랫폼 Runtime에서 비슷한 의도와 감각으로 재현되어야 합니다.

### 디자인과 개발은 같은 모션 용어를 사용합니다

디자이너가 “빠르게 튕기며 나타난다”고 말하고 개발자가 `response = 0.31`, `dampingFraction = 0.76`으로만 구현하면 의도를 공유하기 어렵습니다. Pulse에서는 의미 있는 이름으로 대화합니다.

```text
Spring.quick
Bezier.expo
AnimateTransition.slide
AnimateEffect.bounce
```

숫자는 Token 내부의 구현 세부사항입니다. Feature 코드와 디자인 가이드에서는 의미 있는 이름을 사용합니다.

### 플랫폼 차이는 Pulse가 흡수합니다

iOS, Android, Web은 Spring, Duration, Reverse, Transform Origin, Delay, Timeline, Interruption, Playback Progress를 서로 다르게 표현할 수 있습니다.

Pulse의 공통 언어는 이런 차이를 외부로 노출하지 않습니다. 예를 들어 `playCount: 2`는 모든 플랫폼에서 최초 재생을 포함해 총 두 번 실행한다는 뜻입니다. 각 Renderer는 이 의미를 플랫폼 API로 번역합니다.

### 같은 의도에는 같은 이름을 사용합니다

Feature마다 임의의 Easing, Duration, Scale 값을 작성하지 않습니다.

```swift
// 피한다.
.spring(response: 0.27, dampingFraction: 0.81)

// 사용한다.
.spring(.quick)
```

반복되는 움직임은 Preset으로 정의합니다. 같은 이름은 모든 화면과 플랫폼에서 같은 의도와 유사한 감각을 가져야 합니다.

### 정의와 실행을 분리합니다

Core Model은 움직임을 설명합니다. Renderer는 설명된 움직임을 실제 플랫폼에서 실행합니다.

```text
Pulse DSL
    ↓
Pure Motion Description
    ↓
Timeline Resolution
    ↓
Resolved Schedule
    ↓
Platform Renderer
```

Core Model은 SwiftUI, UIKit, Compose, DOM 객체를 직접 참조하지 않습니다. 플랫폼 UI와의 연결은 Target Adapter와 Renderer가 담당합니다.

### 복잡한 움직임은 작은 단위로 조합합니다

Pulse는 하나의 거대한 Animation 객체로 모든 동작을 표현하지 않습니다.

```text
Easing
    ↓
Motion
    ↓
Pulse
    ↓
Timeline
```

작은 Motion을 Pulse로 묶고, 여러 Pulse를 Timeline으로 구성합니다. 새로운 특수 API를 계속 추가하는 대신 기존 단위를 조합해 복잡성을 해결합니다.

## 공개 언어와 계층

Pulse는 Toss RALLY의 공개 개념을 참고해 독립적으로 구현하는 Motion System입니다. 핵심 개념은 유지하고, 브랜드명 `RALLY`는 `Pulse`로 바꿉니다.

| Toss RALLY | Pulse |
| --- | --- |
| Easing | Easing |
| Motion | Motion |
| Rally | Pulse |
| Timeline | Timeline |
| AnimateTransition | AnimateTransition |
| AnimateEffect | AnimateEffect |
| Playback | Playback |
| Variable | Variable |
| Haptic | Haptic |
| Inspector | Pulse Inspector |
| Pseudo Code | Pulse Spec |
| Framer Plugin | Pulse Studio |
| QA Guide | Pulse Guide |

공개 핵심 계층은 다음과 같습니다.

```text
Easing → Motion → Pulse → Timeline
```

`Cue`는 별도의 공개 핵심 개념으로 도입하지 않습니다. 연극 용어로서 유사한 의미를 가질 수는 있지만, Pulse의 공개 언어에서는 `Pulse`가 기존 Rally의 역할을 직접 담당합니다.

## 핵심 개념과 책임

### Property

**정의:** Property는 Scale, TranslateY, Opacity처럼 시간에 따라 값이 바뀌는 Target의 속성입니다. `from`과 `to`는 각 Property의 시작값과 끝값입니다.

Property는 무엇이 변하는지만 표현합니다. 변화의 속도감은 Easing이, 재생 시간과 여러 Property의 관계는 Motion이 정의합니다.

```text
Property
├── Scale
├── TranslateX / TranslateY
└── Opacity
```

### Easing

**정의:** Easing은 정해진 시간 안에서 값이 얼마나 빠르게 변할지를 정하는 규칙입니다. 시작값과 끝값이 같아도 중간에 변하는 속도가 달라 움직임의 느낌이 달라집니다.

Easing은 시간의 흐름을 정의하는 플랫폼 공통 토큰입니다. Bezier는 가속과 감속의 곡선을, Spring은 반동을 포함한 반응을 표현합니다. Easing은 Motion에 적용합니다.

```text
Easing
├── Bezier
└── Spring
```

```swift
.bezier(.ease)
.bezier(.out)
.bezier(.expo)
.bezier(.back)

.spring(.quick)
.spring(.basic)
.spring(.small)
.spring(.medium)
.spring(.large)
.spring(.slow)
```

- 기능 코드에서 플랫폼 API의 숫자 값을 직접 쓰지 않습니다.
- 토큰 이름은 모든 플랫폼에서 공유합니다.
- 내부 수치는 플랫폼마다 달라질 수 있습니다.
- 이름이 나타내는 시각적 의도와 감각은 일관되게 유지합니다.
- Bezier는 Motion에 지정한 재생 시간을 사용합니다.
- Spring은 토큰의 기본 재생 시간을 사용하며, Motion에 재생 시간을 지정하면 그 값을 우선합니다.

### Motion

**정의:** Motion은 여러 Property를 같은 시간에 함께 바꾸는 변화 묶음입니다. 각 Property의 시작값과 끝값, Easing, 재생 시간, 지연 시간을 담지만 어떤 UI에 적용할지는 정하지 않습니다.

같은 Motion을 카드, 텍스트, 버튼에 각각 적용할 수 있습니다. 실제 UI 대상은 나중에 Pulse가 Target과 연결합니다.

```swift
Motion(easing: .spring(.quick)) {
    Scale(from: 0.9, to: 1)
    TranslateY(from: 20, to: 0)
    Opacity(from: 0, to: 1)
}
```

#### 시간 구간 이해하기

시간 구간은 하나의 Motion이 실제로 변화를 시작해 끝내는 범위입니다. 예를 들어 카드가 나타날 때 다음 세 Property가 0.25초 동안 함께 바뀐다면, 이 전체가 하나의 Motion입니다.

```text
시간          0초                    0.25초
Scale       0.9  ───────────→  1.0
TranslateY   20  ───────────→  0
Opacity       0  ───────────→  1
```

| 구성 요소 | 역할 |
| --- | --- |
| `duration` | Property의 값이 실제로 변하는 시간입니다. |
| `delay` | Motion이 시작하기 전에 기다리는 시간입니다. 시간 구간에는 포함하지 않습니다. |
| Easing | `duration` 안에서 초반·중반·후반에 값이 얼마나 빠르게 변할지를 정합니다. |
| Property | 실제로 변하는 값입니다. 크기, 위치, 투명도가 여기에 해당합니다. |

같은 Motion 안의 Property는 기본적으로 동시에 실행합니다.

```text
Scale       ───────────
TranslateY  ───────────
Opacity     ───────────
```

순차적인 변화는 여러 Motion으로 분리합니다. 예를 들어 먼저 커진 뒤 다시 원래 크기로 돌아오려면 다음처럼 두 Motion으로 나눕니다.

```text
Motion 1: 0.00초 ∼ 0.25초  커짐
Motion 2: 0.25초 ∼ 0.75초  원래 크기로 돌아옴
```

```swift
Pulse(target: target) {
    Motion(easing: .spring(.quick)) {
        Scale(from: 1, to: 1.2)
    }

    Motion(easing: .spring(.basic)) {
        Scale(from: 1.2, to: 1)
    }
}
```

- Motion은 Target을 소유하지 않습니다.
- Motion은 단독으로 재생하지 않습니다.
- 순차 변화는 여러 Motion으로 표현합니다.

### Target

**정의:** Target은 Pulse와 Motion을 실제 플랫폼 UI에 연결하는 식별 가능한 상태 핸들입니다.

Target은 UI 객체 자체가 아닙니다. Target은 식별자와 현재 Motion 값을 보관하고, 플랫폼별 Adapter가 이 값을 실제 UI에 적용합니다. 따라서 Motion은 Target에 연결된 구체적인 SwiftUI, UIKit, Compose, DOM 타입을 알지 않습니다.

SwiftUI에서는 `PulseTarget`이 상태 핸들을, `pulseTarget(_:)` modifier가 View와 상태를 연결하는 Adapter를 담당합니다.

```swift
@PulseTarget private var cardTarget

var body: some View {
    CardView()
        .pulseTarget(cardTarget)
}
```

`@PulseTarget`은 처음부터 보이는 View에 사용합니다. 화면 진입 Motion처럼 첫 재생과 함께 View가 나타나야 한다면 `.hidden`으로 선언합니다.

```swift
@PulseTarget(.hidden)
private var entranceCardTarget
```

`.hidden` Target은 첫 Pulse가 재생되기 전까지 View를 투명하게 유지합니다. 재생을 시작하면 첫 Motion이 Scale, Translate, Opacity의 실제 시작값을 적용합니다. Target 선언에는 `scale: 0.9`나 `translateY: 16` 같은 Motion 값을 반복하지 않습니다.

```swift
private let entrance = Motion(
    properties: [
        .opacity(from: 0, to: 1),
        .scale(from: 0.9, to: 1),
        .translateY(from: 16, to: 0)
    ],
    easing: .spring(.basic)
)
```

두 선언의 차이는 최초 표시 상태뿐입니다.

| 선언 | 재생 전 상태 | 사용 시점 |
| --- | --- | --- |
| `@PulseTarget` | Identity 값으로 보여줍니다. | 이미 화면에 있는 View의 상태를 바꿀 때 사용합니다. |
| `@PulseTarget(.hidden)` | Opacity가 0인 상태로 숨깁니다. | 첫 Motion으로 View를 나타낼 때 사용합니다. |

`.hidden` Target을 나타내려면 첫 Motion이 Opacity를 0에서 표시 값으로 바꿔야 합니다. Scale과 위치 같은 구체적인 시작값은 Motion만 소유합니다.

Target 식별자는 기본적으로 자동 생성합니다. 시간표 추적이나 외부 도구 연동에 안정적인 이름이 필요할 때만 문자열 ID를 전달합니다.

```swift
@PulseTarget(id: "hero-card")
private var heroCardTarget
```

### Pulse

**정의:** Pulse는 하나의 Target에 적용할 Motion들과 재생 정책을 묶은 최소 실행 단위입니다.

Pulse는 하나의 Target에 하나 이상의 Motion을 연결합니다. 시작 지연, 재생 횟수, 재생 방향, 중단 정책, Haptic 같은 연관 정보도 함께 관리합니다.

```text
Pulse
├── Target
├── Motion[]
├── Delay
├── PlayCount
├── Direction
├── InterruptionPolicy
└── Haptic
```

```swift
let favoritePulse = Pulse(
    target: favoriteTarget,
    playCount: 1,
    direction: .normal
) {
    Motion(easing: .spring(.quick)) {
        Scale(from: 1, to: 1.16)
    }

    Motion(easing: .spring(.basic)) {
        Scale(from: 1.16, to: 1)
    }

    Haptic.selection
}
```

- 하나의 Pulse는 하나의 Target만 가집니다.
- 하나의 Pulse에는 여러 Motion을 넣을 수 있습니다.
- Pulse 내부 Motion은 작성한 순서대로 실행합니다.
- 같은 시점에 여러 Pulse가 하나의 Target을 제어하지 않습니다.
- 같은 Target을 동시에 제어하려는 충돌은 Timeline을 실행 스케줄로 계산할 때 검증합니다.

### Timeline

**정의:** Timeline은 Pulse와 다른 Timeline의 시간 관계를 선언해 전체 재생 순서를 만드는 구성 단위입니다.

Timeline은 여러 Pulse를 동시에, 순서대로, 일정한 간격으로 실행하도록 정의합니다. Timeline을 중첩하면 복잡한 시작 시점과 전체 재생 순서를 구성할 수 있습니다.

```text
Timeline
├── Parallel
├── Serial
└── Stagger
```

`Parallel`은 모든 자식을 동시에 시작합니다. `Serial`은 앞 자식이 끝난 뒤 다음 자식을 시작합니다. `Stagger`는 각 자식의 시작 시점을 일정한 간격으로 미룹니다.

```swift
Timeline {
    serial {
        Pulse(target: backgroundTarget) {
            AnimateTransition.fade
        }

        parallel {
            Pulse(target: sheetTarget) {
                AnimateTransition.slide
            }

            Pulse(target: titleTarget) {
                AnimateTransition.scale
            }
        }

        stagger(interval: 0.06) {
            Pulse(target: firstCardTarget) {
                AnimateTransition.slide
            }

            Pulse(target: secondCardTarget) {
                AnimateTransition.slide
            }

            Pulse(target: thirdCardTarget) {
                AnimateTransition.slide
            }
        }
    }
}
```

이 Timeline은 다음처럼 읽혀야 합니다.

```text
1. 배경이 나타납니다.
2. 시트와 제목이 함께 나타납니다.
3. 카드들이 일정한 간격으로 나타납니다.
```

SwiftUI에서는 별도의 Player 상태 객체 없이 Timeline을 직접 재생합니다.

```swift
timeline.play()
```

같은 Target이 포함된 Timeline을 다시 재생하면 이전에 예약한 Motion을 취소하고 처음부터 실행합니다. `target.cancel()`은 해당 Target의 재생만 멈추며 다른 Target의 시간표는 유지합니다.

## Preset 시스템

반복되는 움직임은 개별 화면에서 다시 정의하지 않고 Preset으로 제공합니다. Preset은 재사용할 수 있는 Motion 묶음입니다.

```text
Preset
├── AnimateTransition
└── AnimateEffect
```

### AnimateTransition

**정의:** AnimateTransition은 Target이 한 시각적 상태에서 다른 상태로 전환할 때 쓰는 재사용 가능한 Motion Preset입니다.

애니메이션이 끝난 뒤에도 Target은 바뀐 상태를 유지합니다. 예를 들어 화면을 열거나 닫을 때, 시트를 올리거나 내릴 때 사용합니다.

```swift
AnimateTransition.fade
AnimateTransition.slide
AnimateTransition.scale
```

```swift
Pulse(target: cardTarget) {
    AnimateTransition.slide
}
```

현재 Swift 구현은 Target이 나타나는 `fade`, `scale`, `slide`를 제공합니다. 세 Preset은 재생이 끝나면 Target을 표시된 최종 상태로 유지합니다. 퇴장과 역재생 Transition은 아직 지원하지 않습니다.

### AnimateEffect

**정의:** AnimateEffect는 Target의 기본 상태를 유지한 채, 강조·피드백·반응을 전달하는 재사용 가능한 Motion Preset입니다.

AnimateEffect는 아직 구현하지 않았습니다. 아래 이름은 장기적인 DSL 방향을 설명하는 예시입니다.

애니메이션이 끝나면 Target은 원래 상태로 돌아옵니다. 예를 들어 버튼 탭에 반응하거나, 성공·오류 상태를 강조할 때 사용합니다.

```swift
AnimateEffect.pulse
AnimateEffect.bounce
AnimateEffect.wiggle
AnimateEffect.shiver
AnimateEffect.float
```

```swift
Pulse(target: buttonTarget) {
    AnimateEffect.bounce
}
```

Preset은 호출하자마자 실행되는 함수가 아닙니다. Pulse 안에 넣어 실행 대상을 선언합니다.

```swift
// 피한다.
AnimateEffect.bounce.play(on: target)

// 사용한다.
Pulse(target: target) {
    AnimateEffect.bounce
}
```

Preset은 내부적으로 하나 이상의 Motion으로 풀려야 합니다. 그래야 Timeline 조합, 반복, 역재생, 미리보기, Pulse Spec 변환, 테스트, 플랫폼별 코드 생성에 같은 기준을 적용할 수 있습니다.

## Playback, Variable, Haptic

### Playback

**정의:** Playback은 실행 중인 Pulse 또는 Timeline의 재생 상태와 진행 위치를 제어하는 객체(Handle)입니다.

Playback은 일시 정지, 재개, 취소, 특정 시점으로의 이동 같은 작업을 담당합니다.

```swift
let playback = timeline.play()

playback.pause()
playback.resume()
playback.cancel()
playback.seek(to: 0.5)
```

역재생은 다음처럼 표현할 수 있습니다.

```swift
timeline.backward.play()
```

Timeline의 `parallel`·`serial`·`stagger`는 구성 방식입니다. Playback Handle은 실제 실행 중인 인스턴스를 제어합니다. 두 개념을 같은 타입 이름으로 혼동하지 않습니다.

### Variable

**정의:** Variable은 Motion 정의에서 이름으로 참조하고, 실행할 때 실제 값으로 해석하는 플랫폼 독립적인 입력값입니다.

Variable은 실행 시점의 값을 Motion에 넣는 통로입니다. Gesture 진행도, 사용자 입력, 화면의 크기와 위치, 디자인 도구에서 조정한 파라미터에 사용합니다.

```swift
Motion {
    Scale(to: .variable("selectedScale"))
}
```

Variable은 특정 플랫폼의 상태 객체를 그대로 가리키지 않습니다. Pulse Spec으로 표현할 수 있는 플랫폼 독립 값이어야 합니다.

### Haptic

**정의:** Haptic은 Motion의 시간축에 맞춰 발생하는 촉각 피드백 이벤트입니다. Property처럼 값이 변하는 대상은 아닙니다.

Haptic은 Motion Property가 아니라 별도의 Timeline Event 또는 Pulse 구성 요소로 표현합니다.

```swift
Pulse(target: favoriteTarget) {
    Motion(easing: .spring(.quick)) {
        Scale(from: 1, to: 1.16)
    }

    Haptic.selection
}
```

향후에는 특정 Motion 시작점이나 Timeline Offset에 맞춰 Haptic을 배치할 수 있어야 합니다.

## Pulse Spec과 Runtime Architecture

### Pulse Spec

**정의:** Pulse Spec은 Easing, Motion, Pulse, Timeline을 플랫폼에 의존하지 않는 데이터로 표현하는 공통 계약입니다.

Swift DSL은 Pulse Spec을 작성하는 하나의 방법일 뿐입니다. 시스템의 공통 계약은 플랫폼 독립적인 Motion 표현인 `Pulse Spec`입니다.

```text
Pulse Spec
├── Easing
├── Motion
├── Pulse
├── Timeline
├── Variable
└── Haptic
```

```json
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
```

초기에는 Swift Model로 시작하지만, Core Type은 특정 플랫폼에 종속되지 않게 설계합니다.

```text
Pulse DSL
    ↓
Core Description Model
    ↓
Timeline Resolver
    ↓
Resolved Schedule
    ↓
Platform Renderer
    ↓
Playback Handle
```

### Core Description Model

**정의:** Core Description Model은 Motion을 실행하지 않고, 어떻게 움직여야 하는지만 순수한 값으로 표현하는 플랫폼 독립 계층입니다.

Core는 다음 개념을 순수한 값으로 표현합니다.

```text
Easing
Motion
MotionProperty
MotionValue
Pulse
Timeline
Variable
Haptic
Preset
```

Core Type은 다음 성질을 지향합니다. 프로토콜 채택은 실제 사용 사례가 필요할 때 추가합니다.

```text
Value Type
Deterministic
Testable
Platform Independent
```

### Timeline Resolver

**정의:** Timeline Resolver는 Timeline의 구성을 각 Pulse의 절대 시작 시점과 재생 순서로 계산하는 순수 로직입니다.

Timeline Resolver는 중첩된 Timeline을 Renderer가 바로 실행할 수 있는 평면 스케줄로 풀어냅니다.

```text
Timeline { serial }
├── Pulse A
├── parallel
│   ├── Pulse B
│   └── Pulse C
└── stagger
    ├── Pulse D
    ├── Pulse E
    └── Pulse F
```

```text
Resolved Schedule
├── Pulse A: 0ms
├── Pulse B: 200ms
├── Pulse C: 200ms
├── Pulse D: 600ms
├── Pulse E: 660ms
└── Pulse F: 720ms
```

Platform Renderer는 복잡한 Timeline 구조를 다시 해석하지 않고, 계산된 스케줄만 실행합니다.

### Platform Renderer

**정의:** Platform Renderer는 계산된 스케줄과 Pulse의 공통 의미를 각 플랫폼의 애니메이션 API 호출로 번역하는 실행 계층입니다.

```text
Pulse Core
    ↓
Renderer
    ├── SwiftUI Renderer
    ├── UIKit Renderer
    ├── Compose Renderer
    └── Web Renderer
```

Renderer는 Pulse의 공통 의미를 각 플랫폼 API로 번역합니다.

```text
Spring.quick
├── SwiftUI Animation.spring(...)
├── UIKit UIViewPropertyAnimator / Core Animation
├── Jetpack Compose spring(...)
└── Web Animation API
```

플랫폼별 숫자 파라미터가 완전히 같을 필요는 없습니다. 같은 토큰이 비슷한 속도감과 반응을 재현하는지가 중요합니다.

## 도구와 접근성

Pulse는 애니메이션을 실행하는 Runtime만으로 완성되지 않습니다. 동일한 기준으로 모션을 정의하고, 확인하고, 검수할 도구가 필요합니다.

```text
Pulse
├── Runtime
├── Pulse Spec
├── Pulse Inspector
├── Pulse Studio
└── Pulse Guide
```

### Pulse Inspector

**정의:** Pulse Inspector는 Motion 정의와 실행 결과를 비교·검수하는 개발 및 QA 도구입니다.

Pulse Inspector는 다음을 제공합니다.

- Easing, Motion, Pulse, Timeline 미리보기
- 정방향·역방향 재생과 슬로우 모션
- 토큰 값과 Pulse Spec 확인
- 플랫폼별 코드 생성
- Target Property 변화 확인

### Pulse Studio

**정의:** Pulse Studio는 디자이너가 Pulse의 공통 언어로 인터랙션을 정의하고 Pulse Spec을 만드는 저작 도구입니다.

디자이너가 정의한 모션은 Pulse Spec으로 전달하고, 각 플랫폼 Renderer가 이를 실행합니다.

```text
Designer
    ↓
Pulse Studio
    ↓
Pulse Spec
    ↓
Platform Code
    ↓
Platform Runtime
```

초기에는 별도 Figma Plugin보다 `Pulse Catalog` 또는 웹 기반 Playground로 시작할 수 있습니다.

### Pulse Guide

**정의:** Pulse Guide는 Motion을 설계·구현·검수할 때 같은 기준을 사용하게 하는 운영 가이드입니다.

Pulse Guide는 단순 API 문서가 아닙니다. Easing 토큰과 Preset을 선택하는 기준, Motion과 Timeline을 작성하는 규칙, 플랫폼별 검수 방법, 접근성 대응, QA 체크리스트를 담습니다.

### Accessibility

**정의:** Accessibility는 사용자의 Motion 선호도와 접근성 요구를 Motion System 수준에서 일관되게 반영하는 정책입니다.

Reduce Motion 대응을 각 기능 개발자에게 맡기지 않습니다. Preset 또는 Pulse가 움직임을 줄이거나 대체하는 정책을 정의할 수 있어야 합니다.

```text
큰 이동 + Scale → 짧은 Fade로 대체
Stagger → 동시에 Fade
무한 Float → 제거
강한 Bounce → 약한 Scale 변화
```

```swift
public enum ReducedMotionPolicy {
    case preserve
    case shorten
    case replace
    case remove
}
```

## Public DSL 방향

목표 DSL은 구현 세부사항보다 인터랙션의 의도를 먼저 보여줘야 합니다. 아래 예제는 목표 형태를 나타낸 의사 코드입니다.

```swift
import Pulse

@PulseTarget(.hidden) private var backgroundTarget
@PulseTarget(.hidden) private var sheetTarget
@PulseTarget(.hidden) private var titleTarget
@PulseTarget(.hidden) private var firstCardTarget
@PulseTarget(.hidden) private var secondCardTarget
@PulseTarget(.hidden) private var thirdCardTarget

let popupEntrance = Timeline {
    serial {
        Pulse(target: backgroundTarget) {
            AnimateTransition.fade
        }

        parallel {
            Pulse(target: sheetTarget) {
                AnimateTransition.slide
            }

            Pulse(target: titleTarget) {
                AnimateTransition.scale
            }
        }

        stagger(interval: 0.06) {
            Pulse(target: firstCardTarget) {
                Motion(easing: .spring(.quick)) {
                    TranslateY(from: 16, to: 0)
                    Opacity(from: 0, to: 1)
                }
            }

            Pulse(target: secondCardTarget) {
                AnimateTransition.slide
            }

            Pulse(target: thirdCardTarget) {
                AnimateTransition.slide
            }
        }
    }
}

popupEntrance.play()
```

## 변경하지 않는 설계 결정

다음 결정은 구현 과정에서 유지합니다.

```text
Package Name: Pulse

Core Hierarchy:
Easing → Motion → Pulse → Timeline

Rally 대응 개념:
Pulse

Preset:
AnimateTransition
AnimateEffect

공통 표현:
Pulse Spec

Tooling:
Pulse Inspector
Pulse Studio
Pulse Guide
```

다음 개념은 Pulse의 공개 핵심 계층에 추가하지 않습니다.

```text
Cue
MotionRecipe
SemanticMotion
Sequence를 Timeline 대체 개념으로 사용하는 방식
```

내부 구현에 보조 타입이 필요할 수는 있습니다. 다만 공개 언어의 중심은 바꾸지 않습니다.

`AnimateTransition`, `AnimateEffect`, `Variable`, `Haptic`, `Playback`, `Timeline`이라는 이름도 임의로 단순화하지 않습니다.

## Pulse가 하지 않는 일

Pulse는 다음이 아닙니다.

```text
단순 UIView.animate Wrapper
SwiftUI Effect Collection
Spring Physics Simulation Engine
Feature State Management Framework
Navigation Framework
Gesture Framework
Design Token 저장소만 제공하는 라이브러리
```

Pulse는 위 기능을 내부에서 활용할 수 있습니다. 하지만 시스템의 정체성은 모션 언어입니다.

## 성공 기준

Pulse가 성공적으로 구현되었다면 다음 조건을 만족해야 합니다.

1. 기능 코드에서 플랫폼 API의 Easing 숫자 값을 직접 쓰지 않습니다.
2. 같은 의도의 Motion은 같은 토큰과 Preset을 사용합니다.
3. 하나의 Motion 정의를 여러 Target에 재사용할 수 있습니다.
4. 여러 Target의 재생 순서를 Timeline DSL로 읽을 수 있습니다.
5. Timeline을 실행 스케줄로 순수하게 계산하고 테스트할 수 있습니다.
6. Pulse Core는 SwiftUI와 UIKit에 직접 의존하지 않습니다.
7. 동일한 Pulse Spec을 여러 플랫폼에서 구현할 수 있습니다.
8. 디자이너와 개발자가 같은 Easing과 Preset 이름을 사용합니다.
9. Pulse Inspector 또는 Pulse Catalog에서 Motion을 비교할 수 있습니다.
10. QA는 코드가 아닌 Pulse Spec과 Pulse Guide를 기준으로 결과를 검수할 수 있습니다.

## 최종 선언

> **Pulse는 애니메이션 효과 모음이 아닙니다.**

> **Pulse는 여러 플랫폼에서 같은 움직임을 정의하고, 전달하고, 실행하기 위한 모션 언어 시스템입니다.**

개념별 책임은 이 문서의 [핵심 개념과 책임](#핵심-개념과-책임) 섹션에서 확인합니다.

개발자는 이 문서를 Pulse의 최상위 설계 계약으로 취급합니다. 구현 편의를 이유로 핵심 계층을 재정의하거나, Pulse를 특정 UI Framework의 Animation Wrapper로 축소하지 않습니다.
