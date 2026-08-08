# Pulse

Pulse는 애니메이션의 속도감과 반동을 이름으로 관리하는 Swift 라이브러리입니다.

애니메이션을 만들 때마다 곡선과 재생 시간을 새로 정하면 같은 UI도 화면마다 다른 리듬으로 움직입니다. Pulse는 `Easing.spring(.quick)`, `Easing.bezier(.out)`처럼 의도가 드러나는 이징 토큰을 재사용해 움직임의 기준을 유지합니다.

> Pulse는 현재 개발 중입니다. 지금은 이징 토큰, `Motion` 설명 모델, SwiftUI `Animation` 변환과 순차 재생 API를 제공합니다.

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

`MotionValues`는 `motionValues(_:)`로 SwiftUI View에 적용할 수 있습니다. `PulseTarget`은 값을 SwiftUI 상태로 보관하고, `PulsePlayer`는 `PulseSchedule`에 맞춰 값을 순차 재생합니다.

`MotionValues`는 `MotionProperty`의 시작값과 끝값을 플랫폼과 독립적인 상태값으로 해석합니다. Motion에 없는 Property는 기존 값을 유지합니다.

```swift
var values = MotionValues()

values.applyStartValues(of: entrance)
values.applyEndValues(of: entrance)

RoundedRectangle(cornerRadius: 16)
    .motionValues(values)
```

## SwiftUI에서 Pulse 재생하기

`PulseTarget`은 View가 관찰할 대상 상태이고, `PulsePlayer`는 Target마다 실행 중인 Pulse를 하나만 유지합니다. 같은 Target에 다시 재생을 요청하면 이전 재생을 취소하고 새 Motion의 시작값부터 다시 실행합니다.

```swift
@StateObject private var target = PulseTarget(id: TargetID("hero-card"))
@StateObject private var player = PulsePlayer()

RoundedRectangle(cornerRadius: 16)
    .motionValues(target.values)

Button("Replay") {
    try? player.play(pulse, on: target)
}
```

재생하지 않은 Motion만 멈추려면 `player.cancel(target: target.id)`를 호출하세요. 이미 View에 적용한 값은 유지합니다.

## `Pulse`의 재생 시간 해석하기

`Pulse`는 하나의 `TargetID`와 순서가 있는 Motion 목록을 묶습니다. `makeSchedule()`은 각 Motion의 Delay와 실제 재생 시간을 계산해 순차 시간표를 만듭니다.

```swift
let pulse = Pulse(
    target: TargetID("hero-card"),
    motions: [entrance, settle]
)

let schedule = try pulse.makeSchedule()
```

Spring Motion은 별도 `duration`이 없을 때 해당 Token의 기본 시간을 사용합니다. Motion의 `delay`는 앞 Motion이 끝난 뒤 적용합니다. Property가 비어 있거나 Delay가 음수이거나 재생 시간이 0 이하이면 시간표를 만들 때 오류가 발생합니다.

## 데모에서 움직임 비교하기

[`Demo/PulseDemo/PulseDemo.xcodeproj`](Demo/PulseDemo/PulseDemo.xcodeproj)를 Xcode에서 열고 `PulseDemo` scheme을 실행하세요.

데모에서는 같은 상태 변화에 이징 토큰을 바꾸어 적용하고 움직임을 직접 비교할 수 있습니다.

- 모든 이징 토큰을 한눈에 보여주는 카탈로그
- 같은 왕복 움직임에 Bezier 토큰을 적용한 예제
- 같은 상태 변화에 Spring 토큰을 적용한 예제
- 하나의 Pulse를 실제 `MotionValues`로 재생하는 예제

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
| 프리셋, 타임라인, 핵틱 | 예정 |

## 테스트 실행하기

저장소 루트에서 테스트를 실행하세요.

```bash
swift test
```
