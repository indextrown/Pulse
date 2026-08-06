# Pulse

의미 기반 Motion Token으로 일관된 움직임을 만드는 Swift 라이브러리입니다.

Pulse는 애니메이션마다 숫자와 곡선을 다시 정하는 대신 `spring.quick`, `bezier.out`처럼 의도가 드러나는 이름을 사용합니다. 같은 Token은 같은 움직임을 만들기 때문에 화면이 늘어나도 Motion의 기준을 유지하기 쉽습니다.

> Pulse는 현재 개발 중입니다. 지금은 Easing Token, Motion 설명 모델, SwiftUI 변환 API를 제공합니다.

## 요구 사항

| 항목 | 버전 |
| --- | --- |
| Swift | 6.0 이상 |
| iOS | 17.0 이상 |
| macOS | 14.0 이상 |

## 설치하기

Xcode에서 **File > Add Package Dependencies...**를 선택하고 다음 저장소 주소를 입력하세요.

```text
https://github.com/indextrown/Pulse.git
```

아직 버전 태그를 제공하지 않으므로 Dependency Rule에서 `main` 브랜치를 선택하세요.

`Package.swift`에서는 다음과 같이 추가할 수 있습니다.

```swift
dependencies: [
    .package(
        url: "https://github.com/indextrown/Pulse.git",
        branch: "main"
    )
]
```

Target에는 `Pulse` product를 연결하세요.

```swift
.target(
    name: "YourTarget",
    dependencies: [
        .product(name: "Pulse", package: "Pulse")
    ]
)
```

## 빠르게 시작하기

Spring Token에는 기본 재생 시간이 들어 있습니다. 별도의 duration 없이 바로 사용할 수 있습니다.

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

Bezier Token은 동작마다 재생 시간이 달라질 수 있으므로 duration을 직접 전달해야 합니다.

```swift
.animation(
    Easing.bezier(.out).swiftUIAnimation(duration: 0.6),
    value: isExpanded
)
```

## Easing Token

### Bezier

| Token | 설명 |
| --- | --- |
| `ease` | 균형 있게 가속하고 감속합니다. |
| `out` | 빠르게 출발하고 부드럽게 멈춥니다. |
| `expo` | 초반에 빠르게 도달하고 긴 감속을 남깁니다. |
| `back` | 목적지를 살짝 지나친 뒤 되돌아옵니다. |

### Spring

| Token | 기본 재생 시간 | 설명 |
| --- | ---: | --- |
| `quick` | 0.25초 | 가장 빠르고 직접적으로 반응합니다. |
| `basic` | 0.50초 | 일반적인 상태 변화에 자연스럽게 반응합니다. |
| `small` | 0.38초 | 작은 변화에 빠르게 반응합니다. |
| `medium` | 0.35초 | 빠른 움직임에 약한 반동을 더합니다. |
| `large` | 0.55초 | 큰 움직임에 분명한 반동을 더합니다. |
| `slow` | 1.10초 | 반동 없이 천천히 정착합니다. |

Spring Token의 기본 재생 시간을 바꾸고 싶다면 duration을 직접 전달할 수 있습니다.

```swift
Easing.spring(.large).swiftUIAnimation(duration: 0.7)
```

## Motion 설명하기

`Motion`은 Property 변화, Easing, Duration, Delay를 함께 보존하는 값입니다. 특정 View나 플랫폼에 의존하지 않습니다.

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

SwiftUI에서는 Motion의 Easing과 Duration을 `Animation`으로 변환할 수 있습니다.

```swift
withAnimation(entrance.swiftUIAnimation.delay(entrance.delay)) {
    isVisible = true
}
```

현재 Pulse는 `MotionProperty`를 View에 자동으로 적용하지 않습니다. 애니메이션 대상의 상태 변화는 앱에서 직접 구현해야 합니다.

## 데모 실행하기

[`Demo/PulseDemo/PulseDemo.xcodeproj`](Demo/PulseDemo/PulseDemo.xcodeproj)를 Xcode에서 열고 `PulseDemo` scheme을 실행하세요.

데모에서는 다음 동작을 비교할 수 있습니다.

- 모든 Easing Token을 한 화면에서 확인하는 Catalog
- 같은 왕복 움직임에 적용한 Bezier Token
- 같은 상태 변화에 서로 다르게 반응하는 Spring Token

## 현재 구현 범위

| 기능 | 상태 |
| --- | --- |
| Bezier와 Spring Token | 지원 |
| Motion 설명 모델 | 지원 |
| SwiftUI `Animation` 변환 | 지원 |
| Motion 자동 Playback | 예정 |
| Preset, Timeline, Haptic | 예정 |

## 테스트하기

저장소 루트에서 테스트를 실행하세요.

```bash
swift test
```
