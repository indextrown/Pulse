# Pulse

Pulse는 애니메이션의 속도감과 반동을 이름으로 관리하는 Swift 라이브러리예요.

애니메이션을 만들 때마다 곡선과 재생 시간을 새로 정하면 같은 UI도 화면마다 다른 리듬으로 움직여요. Pulse는 `Easing.spring(.quick)`, `Easing.bezier(.out)`처럼 의도가 드러나는 이징 토큰을 재사용해 움직임의 기준을 유지해요.

| ![Success Timeline](docs/assets/example-success.gif) | ![Timeline](docs/assets/example-timeline.gif) | ![Spring](docs/assets/example-spring.gif) | ![Transition](docs/assets/example-transition.gif) | ![Effect](docs/assets/example-effects.gif) |
| :---: | :---: | :---: | :---: | :---: |
| 성공 화면 Timeline | Serial · Parallel · Stagger | Spring 토큰(짧은 순) | 등장 · 퇴장 Transition | Effect Preset |

> Pulse는 0.x 버전이에요. 1.0 전까지는 마이너 버전에서 공개 API가 바뀔 수 있어요. 바뀐 내용은 [CHANGELOG](CHANGELOG.md)에 적어요.

API 문서는 [Pulse 문서](https://indextrown.github.io/Pulse/)에서 볼 수 있어요. 코드 주석에서 DocC로 만들어 main에 머지될 때마다 GitHub Pages에 올려요.

Pulse의 핵심 개념과 장기적인 설계 원칙은 [Core Philosophy](docs/pulse-motion-system-core-philosophy.md)에서 확인할 수 있어요.

## 목차

**시작하기**
- [요구 사항](#요구-사항) · [설치하기](#설치하기)
- [첫 애니메이션 만들기](#첫-애니메이션-만들기)
- [두 가지 재생 방식](#두-가지-재생-방식)
- [문법 한눈에 보기](#문법-한눈에-보기)

**움직임 설명하기**
- [이징 토큰 선택하기](#이징-토큰-선택하기)
- [`Motion`으로 변화 설명하기](#motion으로-변화-설명하기)
- [Transition Preset으로 등장 Motion 재사용하기](#transition-preset으로-등장-motion-재사용하기)
- [Effect Preset으로 주의 끌기](#effect-preset으로-주의-끌기)

**재생하기**
- [SwiftUI에서 Pulse 재생하기](#swiftui에서-pulse-재생하기)
- [재생 핸들 `PulsePlayback` 다루기](#재생-핸들-pulseplayback-다루기)
- [View를 넣고 뺄 때 재생하기](#view를-넣고-뺄-때-재생하기-transitionpulse_)
- [여러 Pulse의 시간 관계 계산하기](#여러-pulse의-시간-관계-계산하기)

**더 알아보기**
- [`Pulse`의 재생 시간 해석하기](#pulse의-재생-시간-해석하기)
- [Pulse Spec으로 JSON 주고받기](#pulse-spec으로-json-주고받기)
- [데모에서 움직임 비교하기](#데모에서-움직임-비교하기) · [현재 구현 범위](#현재-구현-범위) · [테스트 실행하기](#테스트-실행하기) · [관련 문서](#관련-문서)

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

Dependency Rule은 Up to Next Minor Version, `0.5.0`으로 설정하세요. 0.x에서는 마이너 버전이 오르면 공개 API가 바뀔 수 있어요.

`Package.swift`에서 설치하려면 `dependencies`에 Pulse를 추가하세요.

```swift
dependencies: [
    .package(
        url: "https://github.com/indextrown/Pulse.git",
        .upToNextMinor(from: "0.5.0")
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

`import Pulse` 한 줄이면 돼요. Pulse는 내부에서 플랫폼 독립 코어 모듈 `PulseCore`(이징, Motion, 시간표, 재생 상태)와 SwiftUI 연결 코드로 나뉘어 있고 `Pulse`가 `PulseCore`를 함께 내보내요.

## 첫 애니메이션 만들기

하트 버튼을 누를 때마다 살짝 커졌다가 반동하며 돌아오게 만들어 볼게요. `.pulse(trigger:)`는 `trigger` 값이 바뀔 때마다 블록 안의 `Motion`을 선언 순서대로 재생해요.

<p align="center">
  <img src="docs/assets/first-animation.gif" width="360" alt="하트를 누를 때마다 1.3배로 커졌다가 반동하며 원래 크기로 돌아오는 모습">
</p>

```swift
import SwiftUI
import Pulse

struct LikeButton: View {
    @State private var likeCount = 0

    var body: some View {
        Button {
            likeCount += 1
        } label: {
            Image(systemName: "heart.fill")
                .font(.largeTitle)
                .pulse(trigger: likeCount) {
                    Motion(.scale(from: 1, to: 1.3), easing: .bezier(.out), duration: 0.12)
                    Motion(.scale(from: 1.3, to: 1), easing: .spring(.medium))
                }
        }
    }
}
```

첫 Motion은 0.12초 동안 1.3배로 커지고, 두 번째 Motion은 `.spring(.medium)`의 약한 반동으로 원래 크기에 돌아와요.

Bezier 토큰은 재생 시간을 갖고 있지 않아서 `duration`을 반드시 넘겨야 해요. Spring 토큰은 기본 재생 시간이 있어서 `duration`을 빼도 돼요.

## 두 가지 재생 방식

Pulse는 두 가지 방식으로 재생해요. **값이 바뀔 때마다** 재생하려면 `@State` + `.pulse(trigger:)`를, **원하는 시점에** 재생하려면 `@PulseTarget` + `play()`를 써요. 낼 수 있는 효과는 같고 재생 계기만 달라요. 두 방식을 함께 쓸 수도 있어요.

| | `@State` + `.pulse(trigger:)` | `@PulseTarget` + `play()` |
| --- | --- | --- |
| 선언한 변수 | 변화를 감지할 값. 예: `likeCount` | 움직일 View를 가리키는 Target. 예: `passwordField` |
| 재생 계기 | 값이 이전 값과 달라질 때 | `play`를 호출할 때 |
| 효과를 정하는 곳 | View의 `.pulse(trigger:)` 블록 | `play`를 호출하는 곳 |
| 잘 맞는 상황 | 좋아요 수가 바뀔 때마다 하트 튕기기 | 입력이 틀릴 때마다 같은 입력창 흔들기 |

### ① 값이 바뀔 때마다: `@State` + `.pulse(trigger:)`

```swift
@State private var likeCount = 0

Image(systemName: "heart.fill")
    .pulse(trigger: likeCount) {
        AnimateEffect.pop
    }

Button("좋아요") { likeCount += 1 }
```

`likeCount`가 바뀔 때마다 하트가 튕겨요. Target을 따로 선언하지 않아요.

### ② 원하는 시점에: `@PulseTarget` + `play()`

```swift
@PulseTarget private var passwordField

PasswordField()
    .pulseTarget(passwordField)

Button("확인") {
    if !isPasswordValid {
        passwordField.play(.shiver)
    }
}
```

틀릴 때마다 `play`를 호출하므로 같은 실수를 반복해도 매번 흔들려요.

같은 일을 `@State private var hasError = false`와 `.pulse(trigger: hasError)`로 하면 두 번째 실패에서 `hasError`가 이미 `true`라 값이 바뀌지 않고, 다시 흔들리지 않아요. 오류를 풀어 `true`에서 `false`로 바뀔 때는 오히려 흔들려요. 화면에 이미 의미 있는 값이 있고 그 변화를 보여 주려면 `trigger`를, 다시 재생하려고 `replayCount += 1` 같은 상태를 만들고 있다면 `@PulseTarget`을 쓰세요.

### ③ 함께 쓰기: `.pulse(trigger:target:)`

```swift
@State private var likeCount = 0
@PulseTarget private var heart

Image(systemName: "heart.fill")
    .pulse(trigger: likeCount, target: heart) {
        AnimateEffect.pop
    }

Button("좋아요") { likeCount += 1 }
    .disabled(heart.isPlaying)
Button("멈추기") { heart.cancel() }
```

재생은 값 변화에 맡기고, 밖에서는 직접 선언한 Target으로 `heart.isPlaying`을 읽거나 `heart.cancel()`로 멈춰요. `target:`으로 넘겼으니 `.pulseTarget(heart)`는 따로 붙이지 않아요.

## 문법 한눈에 보기

Pulse 코드는 세 가지 질문에 답해요. **무엇이 어떻게 바뀌나**, **어느 View에 그리나**, **언제 재생하나**예요.

```swift
@PulseTarget private var card                       // 어느 View에 — Target

CardView()
    .pulseTarget(card)

Button("Play") {
    card.play {                                     // 언제 — play를 부를 때
        Motion(                                     // 무엇이 어떻게 — Motion
            .scale(from: 0.9, to: 1),               //   바뀌는 값
            easing: .spring(.medium)                //   속도감
        )
        Haptic.impact(.light)                       //   그 자리에서 진동
    }
}
```

### 무엇이 어떻게 바뀌나

#### 바뀌는 값 하나: `MotionProperty`

`from`에서 `to`로 바뀌는 값 하나예요. 투명도, 크기, 가로 이동, 세로 이동, 회전 다섯 가지가 있어요.

<img src="docs/assets/concept-property.gif" width="360" align="right" alt="opacity, scale, translateX, translateY, rotation 타일이 각각 from 값에서 to 값으로 바뀌는 모습">

```swift
.opacity(from: 0, to: 1)       // 투명 → 보임
.scale(from: 0.4, to: 1)       // 작게 → 원래
.translateX(from: -28, to: 0)  // 왼쪽 → 제자리
.translateY(from: 28, to: 0)   // 아래 → 제자리
.rotation(from: -180, to: 0)   // 반 바퀴 → 0
```

#### 속도감: `Easing`

같은 거리를 가도 Easing에 따라 출발과 멈춤이 달라요. 왼쪽 그래프는 가로가 시간, 세로가 진행도예요. 아래 점선이 시작, 위 점선이 끝이고, 위 점선을 넘으면 반동이에요.

<img src="docs/assets/easing-back.gif" width="360" align="right" alt="bezier(.back) 곡선이 끝 점선을 살짝 넘었다가 돌아오고, 오른쪽 상자도 끝을 지나쳤다가 돌아오는 모습">

```swift
Motion(
    .translateX(from: 0, to: 150),
    easing: .bezier(.back),  // 지나쳤다가 돌아와요
    duration: 0.8
)
```

토큰마다 어떻게 움직이는지는 [이징 토큰 선택하기](#이징-토큰-선택하기)에서 볼 수 있어요.

#### 한 구간: `Motion`

Property 목록, Easing, 시간을 묶으면 Motion 한 구간이에요. `{ }` 블록에 Motion을 여러 개 쓰면 **위에서 아래로 이어서** 재생하고, 사이에 둔 `Haptic`은 앞 Motion이 끝나는 순간 울려요.

<img src="docs/assets/concept-sequence.gif" width="360" align="right" alt="하트가 Motion 1에서 1.4배로 커지고, 경계에서 Haptic이 노랗게 켜진 뒤, Motion 2에서 반동하며 돌아오는 모습. 오른쪽 막대에 재생 위치가 지나가요">

```swift
.pulse(trigger: likeCount) {
    // Motion 1
    Motion(.scale(from: 1, to: 1.4),
           easing: .bezier(.out), duration: 0.3)
    // 경계에서 진동
    Haptic.impact(.light)
    // Motion 2
    Motion(.scale(from: 1.4, to: 1),
           easing: .spring(.large))
}
```

- 각 Motion은 **자기 `from`에서** 출발해요. 앞 Motion의 `to`와 다음 Motion의 `from`을 맞추면 끊김 없이 이어져요. 앞 Spring이 아직 정착하지 않았다면 그 순간의 값에서 이어 가요.
- Motion에 넣지 않은 Property는 앞 Motion이 남긴 값을 유지해요. 어떤 Motion에도 없으면 기본값(투명도 1, 크기 1, 이동 0, 회전 0)이에요.
- 자주 쓰는 Motion 묶음은 이름으로 써요. 등장은 `AnimateTransition.slide`, 주의 끌기는 `AnimateEffect.pop`이에요. `.reversed`를 붙이면 거꾸로 재생해요.
- `{ }` 블록 안에서 `if` · `switch` · `for`를 써요. 조건이 거짓인 `if`는 그 줄을 쓰지 않은 것과 같아요.

```swift
.pulse(trigger: likeCount) {
    Motion(.scale(from: 1, to: 1.4), easing: .bezier(.out), duration: 0.3)
    if isFirstLike {
        Haptic.impact(.light)
    }
    Motion(.scale(from: 1.4, to: 1), easing: .spring(.large))
}
```

### 어디에 그리고 언제 재생하나

#### 값이 바뀔 때마다: `.pulse(trigger:)`

`trigger` 값이 바뀔 때마다 그 View에서 처음부터 재생해요. Target을 따로 선언하지 않아요.

<img src="docs/assets/first-animation.gif" width="360" align="right" alt="하트를 누를 때마다 1.3배로 커졌다가 반동하며 원래 크기로 돌아오는 모습">

```swift
@State private var likeCount = 0

Image(systemName: "heart.fill")
    .pulse(trigger: likeCount) {
        AnimateEffect.pop
    }
```

#### 나타날 때 한 번: `.pulseOnAppear`

View가 화면에 나타날 때 한 번 재생해요. 첫 화면부터 시작값(여기서는 투명하고 16pt 아래)으로 그려서 완성된 모습이 먼저 보이지 않아요.

<img src="docs/assets/concept-appear.gif" width="360" align="right" alt="카드 세 장이 나타날 때마다 아래에서 올라오며 차례로 보이는 모습">

```swift
CardView()
    .pulseOnAppear {
        Motion(
            .opacity(from: 0, to: 1),
            .translateY(from: 16, to: 0),
            easing: .spring(.basic)
        )
    }
```

#### 버튼이나 코드에서: `@PulseTarget` + `play`

Target을 선언해 View에 달고, 버튼에서 Target에 재생을 요청해요. 재생 중인지 보거나 멈출 때도 이 Target을 써요.

<img src="docs/assets/concept-play.gif" width="360" align="right" alt="버튼을 누를 때마다 종 아이콘에 pop, bounce, wiggle, shiver가 재생되는 모습">

```swift
@PulseTarget private var bell

BellIcon()
    .pulseTarget(bell)

Button("wiggle") {
    bell.play(.wiggle)
}
.disabled(bell.isPlaying)
```

#### `if`로 넣고 뺄 때: `.transition(.pulse(_:))`

들어올 때 Transition을, 나갈 때 그 역순을 재생해요. 상태만 바꾸면 돼요.

<img src="docs/assets/concept-transition.gif" width="360" align="right" alt="알림 배너, 사진 카드, 안내 배지가 각각 slide, scale, fade로 사라졌다가 다시 나타나는 모습">

```swift
@State private var isShown = true

if isShown {
    NotificationBanner()
        .transition(.pulse(.slide))
}

Button(isShown ? "숨기기" : "보이기") {
    isShown.toggle()
}
```

#### 여러 View를 한 시간표로: `Timeline`

여러 Target을 순서대로, 동시에, 일정한 간격으로 재생해요.

<img src="docs/assets/concept-timeline.gif" width="360" align="right" alt="아이콘이 scale로, 제목이 slide로 차례로 나타나고, 정보 행 세 줄이 0.08초 간격으로 올라오는 모습. 오른쪽에 지금 재생 중인 단계가 노랗게 켜져요">

```swift
Timeline {
    serial {
        Pulse(target: icon) { AnimateTransition.scale }
        Pulse(target: title) { AnimateTransition.slide }
        stagger(interval: 0.08) {
            Pulse(target: row1) { AnimateTransition.slide }
            Pulse(target: row2) { AnimateTransition.slide }
            Pulse(target: row3) { AnimateTransition.slide }
        }
    }
}
.play()
```

#### 여러 View를 동시에: `parallel`

`parallel` 안의 Pulse는 모두 같은 순간에 시작하고 각자 길이만큼 재생해요. 블록은 가장 늦게 끝나는 Pulse가 끝날 때 끝나서, 뒤에 이어 붙인 요소는 그다음에 시작해요.

<img src="docs/assets/concept-parallel.gif" width="360" align="right" alt="사진(.scale), 제목(.slide), NEW 배지(.fade)가 같은 순간에 나타나기 시작하고, 오른쪽 막대 세 개가 함께 출발해 0.25초와 0.5초에 각자 끝나는 모습">

```swift
Timeline {
    parallel {
        Pulse(target: photo) { AnimateTransition.scale }
        Pulse(target: title) { AnimateTransition.slide }
        Pulse(target: badge) { AnimateTransition.fade }
    }
}
.play()
```

modifier 두 개(`.pulse(trigger:)`, `.pulseOnAppear`)는 Target을 안에서 만들어서 따로 선언하지 않아요. 재생을 멈추거나 재생 중인지 봐야 하면 `@PulseTarget`을 선언해요. 자세한 차이는 [Target이 하는 일](#target이-하는-일)에서 설명해요.

### 재생한 뒤

`play()`는 재생 핸들 `PulsePlayback`을 돌려줘요. 쓰지 않으면 무시해도 돼요.

```swift
card.play(.bounce).onCompletion { state in ... }  // 끝나면
card.cancel()                                     // 이 Target만 멈춰요
card.isPlaying                                    // body에서 읽으면 바뀔 때 다시 그려요
```

## 이징 토큰 선택하기

각 그림의 왼쪽 그래프는 가로가 시간, 세로가 진행도예요. 아래 점선이 시작, 위 점선이 끝이에요. 오른쪽 상자는 같은 Easing으로 150pt를 움직여요.

### Bezier

Bezier 토큰은 정해진 재생 시간 안에서 초반·중반·후반의 속도감을 곡선으로 정해요. 반동보다 가속과 감속의 느낌을 조절할 때 써요. 재생 시간이 없어서 `duration`을 꼭 넘겨요. 그림은 모두 0.8초예요.

<table>
<tr>
<td width="50%" valign="top"><img src="docs/assets/easing-ease.gif" alt=".bezier(.ease) 진행 곡선과 움직임"><br><code>.bezier(.ease)</code> 균형 있게 가속하고 감속해요.</td>
<td width="50%" valign="top"><img src="docs/assets/easing-out.gif" alt=".bezier(.out) 진행 곡선과 움직임"><br><code>.bezier(.out)</code> 빠르게 출발하고 부드럽게 멈춰요.</td>
</tr>
<tr>
<td width="50%" valign="top"><img src="docs/assets/easing-expo.gif" alt=".bezier(.expo) 진행 곡선과 움직임"><br><code>.bezier(.expo)</code> 초반에 거의 도착하고 긴 감속을 남겨요.</td>
<td width="50%" valign="top"><img src="docs/assets/easing-back.gif" alt=".bezier(.back) 진행 곡선과 움직임"><br><code>.bezier(.back)</code> 끝을 살짝 지나쳤다가 되돌아와요.</td>
</tr>
</table>

### Spring

Spring 토큰은 누르거나 놓을 때의 반응을 표현해요. 토큰마다 기본 재생 시간이 있어서 `duration`을 빼도 되고, 필요하면 반동을 더해요. 기본 재생 시간이 짧은 순서예요.

<table>
<tr>
<td width="50%" valign="top"><img src="docs/assets/spring-quick.gif" alt=".spring(.quick) 진행 곡선과 움직임"><br><code>.spring(.quick)</code> 0.25초. 가장 빠르고 직접적으로 반응해요.</td>
<td width="50%" valign="top"><img src="docs/assets/spring-medium.gif" alt=".spring(.medium) 진행 곡선과 움직임"><br><code>.spring(.medium)</code> 0.35초. 빠른 움직임에 약한 반동을 더해요.</td>
</tr>
<tr>
<td width="50%" valign="top"><img src="docs/assets/spring-small.gif" alt=".spring(.small) 진행 곡선과 움직임"><br><code>.spring(.small)</code> 0.38초. 작은 변화에 빠르게 반응해요.</td>
<td width="50%" valign="top"><img src="docs/assets/spring-basic.gif" alt=".spring(.basic) 진행 곡선과 움직임"><br><code>.spring(.basic)</code> 0.50초. 일반적인 상태 변화에 자연스럽게 반응해요.</td>
</tr>
<tr>
<td width="50%" valign="top"><img src="docs/assets/spring-large.gif" alt=".spring(.large) 진행 곡선과 움직임"><br><code>.spring(.large)</code> 0.55초. 큰 움직임에 분명한 반동을 더해요.</td>
<td width="50%" valign="top"><img src="docs/assets/spring-slow.gif" alt=".spring(.slow) 진행 곡선과 움직임"><br><code>.spring(.slow)</code> 1.10초. 반동 없이 천천히 정착해요.</td>
</tr>
</table>

Spring 토큰의 기본 재생 시간을 바꾸려면 `Motion`에 `duration`을 직접 넘기세요.

```swift
Motion(.scale(from: 0.8, to: 1), easing: .spring(.large), duration: 0.7)
```

## `Motion`으로 변화 설명하기

`Motion`은 바뀔 속성, 이징, 재생 시간, 지연 시간을 묶은 설명 값이에요. `Motion`은 어떤 UI에 적용할지를 직접 갖지 않고 움직임을 직접 재생하지도 않아요.

<img src="docs/assets/motion.gif" width="280" align="right" alt="위쪽 entrance 카드가 투명한 상태에서 16pt 아래부터 올라오고, 아래 다섯 타일이 opacity, scale, translateX, translateY, rotation을 하나씩 바꾸며 나타나는 모습">

```swift
let entrance = Motion(
    .opacity(from: 0, to: 1),
    .translateY(from: 16, to: 0),
    easing: .spring(.basic),
    delay: 0.1
)
```

바꿀 Property를 나열하면 돼요. 서버나 디자인 도구에서 받은 배열처럼 이미 `[MotionProperty]`가 있으면 `Motion(properties: list, easing: .spring(.basic))`로 넘겨요.

`Motion`은 `Pulse`나 `.pulse(trigger:)` 블록에 넣어 재생해요. 재생 방법은 [SwiftUI에서 Pulse 재생하기](#swiftui에서-pulse-재생하기)에서 설명해요.

`MotionProperty`로 바꿀 수 있는 속성은 다섯 가지예요.

| Property | 값 |
| --- | --- |
| `.opacity(from:to:)` | 불투명도예요. `0...1`이에요. |
| `.scale(from:to:)` | 크기 배율이에요. |
| `.translateX(from:to:)` · `.translateY(from:to:)` | 원래 위치에서 옮긴 거리(pt)예요. |
| `.rotation(from:to:)` | 회전 각도(도)예요. 양수면 시계 방향으로 돌아요. |

### 재생할 때 값 정하기: Variable

화면 크기나 사용자 입력처럼 선언할 때 모르는 값은 `.variable("이름")`으로 적고, 재생할 때 `variables:`로 넘겨요.

```swift
badge.play(variables: ["selectedScale": isLarge ? 1.4 : 1.2]) {
    Motion(.scale(from: 1, to: .variable("selectedScale")), easing: .bezier(.out), duration: 0.15)
    Motion(.scale(from: .variable("selectedScale"), to: 1), easing: .spring(.medium))
}
```

`Pulse`, `Timeline`, `Motion`의 `resolving(_:)`은 Variable을 숫자로 바꾼 값을 돌려줘요. `variableNames`로 어떤 Variable을 썼는지 확인할 수 있어요. 값을 넘기지 않은 Variable이 남아 있으면 `makeSchedule()`이 `PulseScheduleError.unresolvedVariable`을 던지고, `play()`는 디버그 환경에서 개발 오류로 알려요.

## SwiftUI에서 Pulse 재생하기

같은 Motion을 세 가지 방법으로 재생할 수 있어요. 위에서부터 Target 없이 `.pulse(trigger:)`로, `@PulseTarget`을 선언해 `card.play`로, 이름 붙인 Target을 `TargetID`로 가리켜 재생해요. 데모의 Pulse Preview 화면이에요.

<p align="center">
  <img src="docs/assets/swiftui-play.gif" width="320" alt="세 개의 hero-card 카드가 Replay를 누를 때마다 같은 Motion으로 함께 나타나는 모습. 위에서부터 pulse(trigger:), PulseTarget과 card.play, 이름 있는 Target과 TargetID로 재생해요">
</p>

### Target이 하는 일

`Motion`과 `Pulse`는 "투명도 0→1, 0.25초" 같은 설명 값이라 어느 View를 움직일지 몰라요. **Target**은 "이 움직임을 어느 View에 그릴지" 가리키는 이름표예요. `.pulseTarget(_:)`을 붙인 View는 재생 중에 매 프레임 그 Target의 값을 받아 투명도, 크기, 회전, 위치에 그려요.

```swift
@PulseTarget private var card          // 1. 이름표를 만들고

CardView()
    .pulseTarget(card)                 // 2. View에 달고

Button("Like") { card.play(.bounce) }  // 3. 이름표에 재생을 요청해요
```

SwiftUI의 `@FocusState`와 `.focused(_:)`처럼 선언과 연결이 나뉘어요. 재생 명령이 View 밖(버튼 action)에서 나오거나, 여러 View를 한 시간표로 묶거나, 특정 View의 재생을 멈추고 상태를 봐야 할 때 이 이름표가 필요해요.

View 하나가 알아서 움직이면 이름표를 밖에서 부를 일이 없어요. 그래서 modifier가 Target을 안에서 만들어 감춰요.

| 방법 | Target | 이럴 때 써요 |
| --- | --- | --- |
| [`.pulse(trigger:)` · `.pulseOnAppear`](#target-없이-modifier로-재생하기) | 안에서 만들어요 | View 하나가 나타날 때나 값이 바뀔 때 움직여요 |
| [`@PulseTarget` + `card.play`](#pulsetarget으로-선언하고-재생하기) | 직접 선언해요 | 버튼에서 재생하거나 멈추고, 재생 중인지 봐요 |
| [`Timeline`](#여러-pulse의-시간-관계-계산하기) | 여러 개를 선언해요 | 여러 View를 한 시간표로 움직여요 |
| [`.transition(.pulse(_:))`](#view를-넣고-뺄-때-재생하기-transitionpulse_) | 없어요 | `if`로 View를 넣고 빼요. SwiftUI가 시간을 정해요 |

### Target 없이 modifier로 재생하기

SwiftUI의 `keyframeAnimator(initialValue:trigger:)`처럼 View에 Motion을 바로 붙여요. `pulse(trigger:)`는 `trigger` 값이 바뀔 때마다 그 View에서 Motion을 처음부터 재생해요. 처음 나타날 때는 재생하지 않아요.

```swift
struct LikeButton: View {
    @State private var likeCount = 0

    var body: some View {
        Button("좋아요 \(likeCount)") {
            likeCount += 1
        }
        .pulse(trigger: likeCount) {
            AnimateEffect.pop
        }
    }
}
```

View가 나타날 때 재생하려면 `pulseOnAppear`를 써요. 첫 body부터 첫 Motion의 시작값(`.slide`면 투명하고 16pt 아래)으로 그려서 완성 상태가 먼저 보이지 않아요.

```swift
CardView()
    .pulseOnAppear {
        AnimateTransition.slide
    }
```

나타날 때 재생하고 버튼으로 다시 재생하려면 `pulse(trigger:)`에 `playsOnAppear: true`를 넘겨요. 같은 View에 `pulseOnAppear`와 `pulse(trigger:)`를 함께 붙이면 Target이 둘이 되어 값이 겹쳐 그려져요.

```swift
@State private var replayCount = 0

CardView()
    .pulse(trigger: replayCount, playsOnAppear: true) {
        AnimateTransition.slide
    }

Button("Replay") {
    replayCount += 1
}
```

modifier로 시작했는데 재생 중인지 보거나 멈춰야 하면, Target을 선언해 `target:`으로 넘기세요. 재생 코드는 그대로 두고 밖에서 `card.isPlaying`과 `card.cancel()`을 쓸 수 있어요. 이때 `.pulseTarget(_:)`은 따로 붙이지 않아요.

```swift
@PulseTarget private var card

CardView()
    .pulse(trigger: replayCount, target: card) {
        AnimateEffect.bounce
    }

Button("Stop") { card.cancel() }
    .disabled(!card.isPlaying)
```

### `@PulseTarget`으로 선언하고 재생하기

Target을 선언하고 `.pulseTarget(_:)`으로 View에 연결한 뒤, Target에 `play`를 요청해요.

```swift
struct HeroCardExample: View {
    @PulseTarget private var heroCard

    var body: some View {
        VStack(spacing: 24) {
            RoundedRectangle(cornerRadius: 16)
                .fill(.blue)
                .frame(width: 220, height: 120)
                .pulseTarget(heroCard)

            Button("Replay") {
                heroCard.play {
                    Motion(.scale(from: 0.9, to: 1), easing: .spring(.medium))
                    Haptic.impact(.light)
                }
            }
        }
    }
}
```

Preset은 이름만 넘겨요. 재생 횟수, 방향, 겹친 요청 정책, Variable 값도 `play`에 넘겨요.

```swift
heroCard.play(.bounce)
heroCard.play(.slide.reversed)
heroCard.play(.float, playCount: .infinite)
heroCard.play(playCount: 3, direction: .alternate) { ... }
heroCard.play(variables: ["selectedScale": 1.3]) { ... }
```

Target을 만드는 방법은 세 가지예요.

| 선언 | 처음 모습 | 이럴 때 써요 |
| --- | --- | --- |
| `@PulseTarget var card` | 보여요 | 이미 보이는 View의 상태 변화예요 |
| `@PulseTarget(.hidden) var card` | 투명해요 | 첫 재생과 함께 나타나는 View예요. 첫 Motion이 Opacity를 `0`에서 표시 값으로 바꿔야 해요 |
| `@PulseTarget("hero-card") var card` | 보여요(`.hidden`도 넘길 수 있어요) | 같은 이름의 `TargetID`나 Pulse Spec의 `"target"`으로도 가리켜요 |

이름을 붙인 Target은 `Pulse(target: "hero-card") { ... }.play()`로도 재생돼요. `TargetID` 자리에는 문자열을 바로 써요. 같은 이름으로 연결된 View가 여러 개면 모두 같은 값으로 그려요.

### 다시 재생하기와 멈추기

같은 Target에 다시 `play`하면 새 재생이 그 Target을 가져가고 첫 Motion의 시작값부터 실행해요. 이전 재생은 다음 프레임부터 그 Target을 그리지 않아요. 재생을 멈추려면 `heroCard.cancel()`을 호출하세요. 그 Target만 재생에서 빠지고 마지막으로 그린 값을 유지해요.

재생 중인지는 `heroCard.isPlaying`으로 확인할 수 있어요. `body`에서 읽으면 마운트된 Target의 재생이 시작되거나 끝날 때 View를 다시 그려요. 재생이 끝난 뒤의 갱신은 다음 런루프에 일어나요.

```swift
Button("Replay") {
    heroCard.play(.pop)
}
.disabled(heroCard.isPlaying)
```

### SwiftUI 상태에 맞춰 재생하기

재생은 SwiftUI가 이미 주는 신호에 연결해요. 직접 시간을 기다리는 코드(`Task.sleep`, `DispatchQueue.main.asyncAfter`)는 필요하지 않아요. Pulse가 화면에 그려진 프레임을 기준으로 재생 시작 시각을 정해요.

| 언제 | 어떻게 |
| --- | --- |
| View 하나가 나타날 때 | `.pulseOnAppear { ... }` |
| 값이 바뀔 때 View 하나를 | `.pulse(trigger: value) { ... }` |
| 버튼을 누를 때 | 버튼 action에서 `card.play { ... }` |
| 화면이 나타날 때 여러 View를 | 화면의 `.onAppear { Timeline { ... }.play() }` |
| 값이 바뀔 때 여러 View를 | `.onChange(of: value) { Timeline { ... }.play() }` |
| `if`로 View를 넣고 뺄 때 | `.transition(.pulse(.slide))` |

### 재생 횟수와 방향, 겹친 요청 정하기

`play`나 `Pulse`에 `playCount`, `direction`, `interruption`을 넘기면 같은 Motion을 여러 번 재생하거나 거꾸로 재생할 수 있어요.

```swift
// 커졌다 작아지기를 3번 반복해요.
badge.play(playCount: 3, direction: .alternate) {
    Motion(.scale(from: 1, to: 1.12), easing: .bezier(.ease), duration: 0.2)
}

// 멈출 때까지 계속 떠다녀요.
let floating = icon.play(.float, playCount: .infinite)
floating.cancel()
```

| 매개변수 | 값 | 동작 |
| --- | --- | --- |
| `playCount` | `1`(기본값), `3` 같은 정수, `.infinite` | 선언한 Motion 전체를 몇 번 재생할지예요. `.infinite`는 `cancel()`할 때까지 반복하고, Timeline 안의 Pulse에는 쓸 수 없어요. |
| `direction` | `.normal`(기본값), `.reverse`, `.alternate` | `.reverse`는 마지막 Motion부터 거꾸로, `.alternate`는 정방향과 역방향을 번갈아 재생해요. |
| `interruption` | `.replace`(기본값), `.ignore` | 같은 Target이 재생 중일 때 새 요청이 오면 `.replace`는 새 재생이 가져가고, `.ignore`는 새 요청을 무시하고 진행 중인 재생을 돌려줘요. |

### 재생하면서 햅틱 울리기

Motion Builder 안에 `Haptic`을 쓰면 그 자리에서 햅틱이 울려요. 앞 Motion이 끝나는 시각이 햅틱 시각이에요. 맨 앞에 쓰면 재생이 시작될 때 울려요.

```swift
likeButton.play {
    Haptic.selection                 // 재생이 시작될 때
    AnimateEffect.bounce
    Haptic.impact(.light)            // bounce가 끝날 때
}
```

| `Haptic` | SwiftUI 피드백 |
| --- | --- |
| `.selection` | `.selection` |
| `.success` · `.warning` · `.error` | 같은 이름의 피드백 |
| `.impact(.light)` · `.impact(.medium)` · `.impact(.heavy)` | `.impact(weight:)` |

Motion 없이 `Haptic`만 써도 돼요. 재생이 시작될 때 울리고 바로 끝나며, View의 모습은 바뀌지 않아요. Timeline 안에 두면 그 Pulse가 시작하는 시각에 울려요.

```swift
Button("저장") { saveCount += 1 }
    .pulse(trigger: saveCount) {
        Haptic.success
    }
```

햅틱은 `.pulseTarget(_:)`을 붙인 View의 `sensoryFeedback`으로 울려요. 재생 중인 Target이 화면에 있을 때만 울리고, `seek(to:)`로 건너뛴 구간의 햅틱은 울리지 않아요. 반복 재생하면 반복할 때마다 울려요.

### 동작 줄이기 설정 따르기

기기의 "동작 줄이기"가 켜져 있으면 Pulse는 위치, 크기, 회전 변화를 그리지 않고 끝 상태로 바로 보여 줘요. 불투명도 변화는 그대로 재생하므로 나타나고 사라지는 것은 알 수 있어요. 재생 시간과 완료 시점, 햅틱은 바뀌지 않아요.

설정과 상관없이 정하려면 상위 View에 `pulseReduceMotion(_:)`을 붙이세요.

```swift
ContentView()
    .pulseReduceMotion(.never)   // .automatic(기본값) · .always · .never
```

## 재생 핸들 `PulsePlayback` 다루기

Target의 `play`, `Pulse`와 `Timeline`의 `play()`는 재생 핸들 `PulsePlayback`을 돌려줘요. Target이 어느 View를 움직일지 가리킨다면, `PulsePlayback`은 방금 시작한 재생 하나를 가리켜요. 돌려받은 값을 쓰지 않아도 경고가 나지 않으므로 멈추거나 옮길 필요가 없으면 무시해도 돼요.

여러 View를 묶은 Timeline에서 차이가 분명해요. `card.cancel()`은 그 Target만 멈추고, `timeline.play()`로 받은 `playback.cancel()`은 그 Timeline 전체를 멈춰요. 같은 핸들로 `pause()`, `resume()`, `seek(to:)`도 써요.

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
| `state` | `.armed`(시작 전), `.running`, `.paused`, `.finished`, `.cancelled` 중 하나예요. |
| `progress` | 시간표 길이 대비 진행도예요. `0...1`이에요. |
| `pause()` · `resume()` | 멈췄다가 멈춘 곳에서 다시 재생해요. 멈춘 동안의 시간은 더하지 않아요. |
| `seek(to:)` | 진행도 위치(`0...1`)로 옮겨요. 시작 전에 부르면 재생이 시작될 때 그 위치에서 출발해요. |
| `cancel()` | 재생을 취소해요. 각 Target은 마지막으로 그린 값을 유지해요. |
| `isCompleted` | `.finished`나 `.cancelled`면 `true`예요. |
| `onCompletion { state in }` | 재생이 끝나거나 취소되면 다음 런루프에 한 번 불러요. 이미 끝났으면 등록한 다음 런루프에 불러요. |
| `await completion` | 끝날 때까지 기다렸다가 `.finished`나 `.cancelled`를 돌려줘요. |

재생이 끝난 뒤 할 일은 `play()`가 돌려준 핸들의 `onCompletion`으로 연결하세요. Target의 `play`, `Pulse`, `Timeline` 모두 같은 방법이에요.

```swift
toast.play(.fade.reversed).onCompletion { state in
    if state == .finished {
        isToastShown = false
    }
}

// async 함수 안에서는 기다릴 수도 있어요.
let state = await Timeline { ... }.play().completion
```

`play()`를 부른 즉시 시간이 흐르지는 않아요. 재생은 `.armed`로 시작해 각 Target의 시작값을 그리고, 그때 화면에 있는 모든 Target이 시작 상태로 그려진 뒤 화면 갱신이 안정된 프레임에서 `.running`이 돼요. 원점은 실제로 그려진 프레임으로 정하므로 화면 진입 중에도 애니메이션은 처음부터 재생돼요. 자세한 규칙은 [Timeline 최초 진입 애니메이션 동기화](docs/timeline-initial-playback-troubleshooting.md)를 참고하세요.

이전 버전의 `PulsePlayer`는 없어졌어요. 재생 상태가 필요하면 `play()`가 돌려주는 `PulsePlayback`을 보관하세요.

## View를 넣고 뺄 때 재생하기: `.transition(.pulse(_:))`

`if`로 넣고 빼는 View에는 `AnyTransition.pulse(_:)`를 붙여요. 들어올 때 Transition을, 나갈 때 그 역순을 재생하고, SwiftUI는 퇴장 Motion이 끝날 때까지 View를 남겨 둬요. Transition이 자기 재생 시간을 가지므로 `withAnimation` 없이 상태만 바꾸면 돼요.

<img src="docs/assets/transition.gif" width="320" align="right" alt="fade, scale, slide 카드가 퇴장 Motion으로 사라졌다가 등장 Motion으로 다시 나타나는 모습">

```swift
if isCardShown {
    CardView()
        .transition(.pulse(.slide))
}

Button(isCardShown ? "숨기기" : "보이기") {
    isCardShown.toggle()
}
```

| 쓰는 법 | 들어올 때 | 나갈 때 |
| --- | --- | --- |
| `.pulse(.slide)` | `.slide` | `.slide.reversed` |
| `.pulse(insertion: .slide, removal: .fade.reversed)` | `.slide` | `.fade.reversed` |
| `.pulse { Motion(...) }` | 블록의 Motion | 블록의 Motion을 뒤집은 것 |

Transition은 SwiftUI가 시간을 정해요. 재생 핸들, 완료 콜백, 햅틱은 없고 동작 줄이기 설정은 따라요. 재생을 제어해야 하면 아래처럼 Target에 Preset을 재생하세요.

## Transition Preset으로 등장 Motion 재사용하기

`AnimateTransition`은 반복해서 사용하는 등장 Motion을 이름으로 제공해요. Preset은 하나 이상의 `Motion`으로 풀려서, Target에 이름만 넘기거나 Motion Builder 안에 섞어 쓸 수 있어요.

```swift
struct PresetExample: View {
    @PulseTarget(.hidden) private var card

    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(.blue)
            .frame(width: 220, height: 120)
            .pulseTarget(card)
            .onAppear {
                card.play(.slide)
            }
    }
}
```

| Preset | 동작 |
| --- | --- |
| `AnimateTransition.fade` | 현재 위치와 크기를 유지하며 나타나요. |
| `AnimateTransition.scale` | 작은 크기에서 원래 크기로 커지며 나타나요. |
| `AnimateTransition.slide` | 아래쪽에서 원래 위치로 이동하며 나타나요. |

재생이 끝나면 Target은 표시된 최종 상태를 유지해요.

### 퇴장 Motion 만들기

`reversed`는 Motion 순서와 각 Property의 시작값 · 끝값을 뒤집어요. 등장 Preset을 뒤집으면 같은 경로로 사라지는 퇴장 Motion이 돼요. Target으로 재생할 때는 View를 실제로 지우는 일을 완료 콜백에서 해요.

```swift
card.play(.slide.reversed).onCompletion { state in
    if state == .finished {
        isCardShown = false
    }
}
```

`Motion`과 `MotionProperty`에도 `reversed`가 있어요.

## Effect Preset으로 주의 끌기

`AnimateEffect`는 제자리에서 움직였다가 원래 상태로 돌아오는 Motion을 이름으로 제공해요. 버튼을 눌렀을 때나 입력이 틀렸을 때처럼 상태는 그대로 두고 눈길만 끌 때 써요.

<img src="docs/assets/effects.gif" width="300" align="right" alt="카드에 pop, bounce, wiggle, shiver Effect를 차례로 재생하는 모습">

```swift
@PulseTarget private var card

CardView()
    .pulseTarget(card)

HStack {
    Button("pop") { card.play(.pop) }
    Button("bounce") { card.play(.bounce) }
    Button("wiggle") { card.play(.wiggle) }
    Button("shiver") { card.play(.shiver) }
}
```

| Preset | 동작 |
| --- | --- |
| `AnimateEffect.pop` | 살짝 커졌다가 원래 크기로 돌아와요. |
| `AnimateEffect.bounce` | 위로 튀었다가 Spring으로 내려와요. |
| `AnimateEffect.wiggle` | 좌우로 몇 번 기울었다가 바로 서요. |
| `AnimateEffect.shiver` | 좌우로 짧게 떨려요. 입력 오류를 알릴 때 써요. |
| `AnimateEffect.float` | 위로 떴다가 내려와요. `playCount: .infinite`와 함께 쓰면 계속 떠다녀요. |

`AnimateEffect`도 `AnimateTransition`처럼 Motion Builder 안에 쓸 수 있어요.

## `Pulse`의 재생 시간 해석하기

`Pulse`는 하나의 `TargetID`와 순서가 있는 Motion 목록을 묶어요. `makeSchedule()`은 각 Motion의 Delay와 실제 재생 시간을 계산해 순차 시간표를 만들어요.

```swift
let pulse = Pulse(
    target: "hero-card",
    motions: [entrance, settle]
)

let schedule = try pulse.makeSchedule()
```

`TargetID`로 만든 Pulse도 `play()`로 재생할 수 있어요. 같은 ID로 `.pulseTarget(_:)`에 연결된 View가 있으면 그 View에 그려요. 예를 들어 `@PulseTarget("hero-card")`로 연결한 View는 `Pulse(target: "hero-card") { ... }.play()`로도 재생돼요. 같은 ID로 연결된 View가 여러 개면 모두 같은 값으로 그려요.

Spring Motion은 별도 `duration`이 없을 때 해당 Token의 기본 시간을 사용해요. Motion의 `delay`는 앞 Motion이 끝난 뒤 적용해요. Property가 비어 있거나 Delay가 음수이거나 재생 시간이 0 이하이면 시간표를 만들 때 오류가 발생해요.

## 여러 Pulse의 시간 관계 계산하기

`Timeline`은 여러 Pulse를 언제 시작할지 설명해요. 최상위 요소와 `serial`은 앞 요소가 끝난 뒤 다음 요소를 시작하고 `parallel`은 자식 요소를 같은 시점에 시작해요. `stagger(interval:)`는 선언한 요소의 시작 시점을 일정한 간격으로 늦춰요.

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

`makeSchedule()`은 중첩된 시간 관계를 각 Motion의 절대 시작·종료 시점으로 바꿔요. 같은 Target을 제어하는 Motion 구간이 겹치면 오류가 발생해요. 앞 Motion의 종료 시점과 다음 Motion의 시작 시점이 같으면 정상적인 연속 실행으로 처리해요.

SwiftUI에서 Timeline을 직접 재생하려면 각 Pulse를 화면에 마운트된 Target(`PulseTarget` 또는 같은 `TargetID`를 쓰는 View)과 연결하고 `play()`를 호출하세요. 별도의 Player나 SwiftUI 상태 객체는 필요하지 않아요.

<img src="docs/assets/timeline.gif" width="240" align="right" alt="성공 화면의 아이콘, 제목, 정보 행, 버튼이 Timeline 순서대로 나타나는 모습">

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

`Timeline { }`과 `serial` · `parallel` · `stagger(interval:)` 안에서도 `for` · `if` · `switch`를 써요. 목록의 줄을 차례로 띄울 때는 `for`로 Pulse를 만들어요. `stagger` 안에서 조건이 거짓인 `if`는 간격 자리도 차지하지 않아요.

```swift
Timeline {
    stagger(interval: 0.05) {
        for rowTarget in rowTargets {
            Pulse(target: rowTarget) { AnimateTransition.slide }
        }
    }
    if showsBadge {
        Pulse(target: badgeTarget) { AnimateEffect.pop }
    }
}
.play()
```

같은 Target이 포함된 Timeline을 다시 재생하면 새 재생이 그 Target들을 가져가고 새 시간표를 처음부터 실행해요. `PulseTarget.cancel()`을 호출하면 해당 Target만 재생에서 빠지고 다른 Target은 계속 재생해요. `play()`가 돌려준 `PulsePlayback`의 `cancel()`은 Timeline 전체를 멈춰요.

Timeline 안의 Pulse도 `TargetID`로 만들 수 있어요. 같은 ID로 연결된 View가 있으면 재생돼요.

## Pulse Spec으로 JSON 주고받기

`PulseSpec`은 `Pulse`와 `Timeline`을 플랫폼에 의존하지 않는 JSON으로 써요. 디자인 도구나 서버가 만든 Motion을 앱에서 읽어 재생하거나, Swift로 만든 Motion을 다른 플랫폼에 넘길 때 써요.

```swift
let data = try PulseSpec.pulse(likePulse).jsonData()

if case .pulse(let pulse) = try PulseSpec(json: data) {
    pulse.play()   // 같은 TargetID로 연결된 View에서 재생해요.
}
```

```json
{
  "schemaVersion": 1,
  "type": "pulse",
  "target": "like-button",
  "playCount": 1,
  "direction": "normal",
  "interruption": "replace",
  "motions": [
    { "easing": "bezier.out", "duration": 0.15, "properties": { "scale": { "from": 1, "to": { "variable": "selectedScale" } } } },
    { "easing": "spring.medium", "properties": { "scale": { "from": { "variable": "selectedScale" }, "to": 1 } } }
  ],
  "haptics": [{ "haptic": "selection", "afterMotionCount": 0 }]
}
```

| 필드 | 값 |
| --- | --- |
| `schemaVersion` | 지금은 `1`만 읽어요. 다른 값이면 `DecodingError`를 던져요. |
| `type` | `"pulse"`나 `"timeline"`이에요. Timeline은 `nodes`에 `{ "type": "serial" \| "parallel" \| "stagger" \| "pulse", ... }`를 넣어요. |
| `easing` | `"bezier.ease"`, `"spring.quick"`처럼 `종류.토큰`이에요. |
| `properties` | `opacity`, `scale`, `translateX`, `translateY`, `rotation`을 키로 쓰고, 값은 숫자나 `{ "variable": "이름" }`이에요. |
| `haptics` | `"selection"`, `"success"`, `"warning"`, `"error"`, `"impact.light"` 같은 이름과 몇 번째 Motion 뒤에 울릴지(`afterMotionCount`)예요. |

`duration`, `delay`, `playCount`, `direction`, `interruption`, `haptics`는 생략하면 기본값으로 읽어요. 한 Motion에 같은 종류의 Property가 두 번 있으면 쓸 수 없어요.

## 데모에서 움직임 비교하기

[`Demo/PulseDemo/PulseDemo.xcodeproj`](Demo/PulseDemo/PulseDemo.xcodeproj)를 Xcode에서 열고 `PulseDemo` scheme을 실행하세요.

데모에서는 같은 상태 변화에 이징 토큰을 바꾸어 적용하고 움직임을 직접 비교할 수 있어요. README 맨 위의 예제 GIF도 이 데모를 녹화한 거예요.

- README의 첫 애니메이션과 `Motion` 예제를 그대로 재생하는 README Tutorial 화면
- README 맨 위 예제 GIF용 Showcase · Transition, Showcase · Effect 화면
- 모든 이징 토큰을 한눈에 보여주는 카탈로그
- 같은 왕복 움직임에 Bezier 토큰과 Spring 토큰을 적용한 예제(`playCount`와 `.alternate`로 왕복해요)
- Target 없는 `.pulse(trigger:)`, `@PulseTarget`의 `play`, 이름 있는 Target에 같은 Motion을 재생하는 예제
- `@PulseTarget`과 `@PulseTarget(.hidden)`의 시작 상태를 비교하는 예제
- 직접 작성한 Motion, `AnimateTransition` Preset, `.transition(.pulse(_:))`를 비교하는 예제
- Serial, Parallel, Stagger를 실제 여러 Target에 재생하는 Timeline 예제
- 완료 화면의 요소를 단계적으로 보여주는 실전 Timeline 예제
- `AnimateEffect`와 햅틱, 등장 · 퇴장, 반복 · 왕복 · 무시 재생 정책, Variable, Pulse Spec, 동작 줄이기를 확인하는 Motion Features 화면
- Push, Zoom 전환, Sheet, Tab 전환, 조건부 삽입에서 같은 Timeline의 첫 진입을 확인하는 Core v3 Spike 화면

## 현재 구현 범위

| 기능 | 상태 |
| --- | --- |
| Bezier와 Spring 토큰 | 지원 |
| `Motion` 설명 모델과 회전을 포함한 Property 다섯 가지 | 지원 |
| Variable(`.variable("이름")`, `resolving(_:)`, `play(variables:)`) | 지원 |
| `Pulse` 순차 시간표, Timeline Serial · Parallel · Stagger 시간표 | 지원 |
| `.pulse(trigger:target:)` · `.pulseOnAppear`, `@PulseTarget` · `@PulseTarget("이름")`, `target.play` | 지원 |
| SwiftUI Transition `.transition(.pulse(_:))` | 지원 |
| 재생 핸들 `PulsePlayback`(pause, resume, seek, progress, cancel)과 완료 콜백 | 지원 |
| 재생 정책(`playCount`, `direction`, `interruption`) | 지원 |
| `AnimateTransition`(`fade`, `scale`, `slide`, `reversed`)과 `AnimateEffect`(`pop`, `bounce`, `wiggle`, `shiver`, `float`) | 지원 |
| 햅틱(`Haptic`) | 지원 |
| 동작 줄이기(`pulseReduceMotion`) | 지원 |
| Pulse Spec(JSON) | 지원 |
| DocC 문서 | 지원 |
| UIKit Renderer, Pulse Inspector | 예정 |

## 테스트 실행하기

저장소 루트에서 테스트를 실행하세요.

```bash
swift test
```

`PulseCore`가 UI 프레임워크를 가져오지 않는지, `Sources/`에 지운 최초 진입 우회 코드(`CADisplayLink`, `Task.sleep` 등)가 다시 들어오지 않았는지는 스크립트로 확인해요.

```bash
sh Scripts/check-core-imports.sh
```

PR과 `main` push에서는 GitHub Actions(`.github/workflows/ci.yml`)가 macOS에서 `swift build`, `swift test`, 위 스크립트, 데모 앱 Release 빌드, DocC 빌드를 돌려요.

DocC 문서는 Xcode에서 Product > Build Documentation으로 열거나 명령으로 만들어요.

```bash
xcodebuild docbuild -scheme Pulse -destination 'generic/platform=macOS'
```

## 관련 문서

- [Pulse 문서](https://indextrown.github.io/Pulse/) · [PulseCore 문서](https://indextrown.github.io/Pulse/core/documentation/pulsecore/): DocC로 만든 API 문서예요. `sh Scripts/build-docs.sh`로 로컬에서도 만들 수 있어요.
- [CHANGELOG](CHANGELOG.md): 버전별로 바뀐 내용이에요.
- [Core Philosophy](docs/pulse-motion-system-core-philosophy.md): Pulse의 핵심 개념과 설계 원칙이에요.
- [Timeline 최초 진입 애니메이션 동기화](docs/timeline-initial-playback-troubleshooting.md): 재생 시작 시각을 정하는 원점 규칙과 알려진 한계예요.
- [Core v3 다시 짓기 테크 스펙](docs/01_core-v3-rebuild/tech-spec.md): 지금 재생 코어의 요구사항, 결정, 검증 기록이에요.
- [SpikeTools](Demo/PulseDemo/SpikeTools/README.md): 데모 Spike 화면을 녹화해 프레임마다 읽는 방법이에요.
