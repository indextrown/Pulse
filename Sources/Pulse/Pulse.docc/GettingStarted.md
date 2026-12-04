# Pulse로 SwiftUI View 움직이기

View 하나에 Motion을 붙이는 방법부터 여러 View를 한 시간표로 묶는 방법까지 순서대로 알아봐요.

## Overview

Pulse는 재생 방법을 세 가지로 나눠요. View 하나만 움직이면 modifier를, 버튼에서 직접 재생하거나 재생을 제어하려면 Target을, `if`로 넣고 빼는 View에는 Transition을 써요.

### View 하나에 Motion 붙이기

`pulse(_:trigger:playsOnAppear:motions:)`는 `trigger` 값이 바뀔 때마다 블록 안의 Motion을 선언 순서대로 재생해요. 나타날 때 재생하려면 `pulseOnAppear(_:motions:)`를 써요.

```swift
CardView()
    .pulseOnAppear(.hidden) {
        AnimateTransition.slide
    }
```

### Target을 선언하고 직접 재생하기

``PulseTarget``을 선언하고 `pulseTarget(_:)`으로 View에 연결하면, 버튼 action에서 `Pulse`나 `Timeline`을 재생할 수 있어요. `play()`는 재생 핸들 `PulsePlayback`을 돌려줘요.

```swift
struct HeroCard: View {
    @PulseTarget(.hidden) private var cardTarget

    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .pulseTarget(cardTarget)
            .onAppear {
                Pulse(target: cardTarget, playCount: 2, direction: .alternate) {
                    Motion(properties: [.scale(from: 1, to: 1.1)], easing: .bezier(.ease), duration: 0.2)
                }
                .play { state in
                    print("끝났어요: \(state)")
                }
            }
    }
}
```

### View를 넣고 뺄 때 재생하기

`AnyTransition.pulse(_:)`를 쓰면 `if`로 View를 넣을 때 등장 Motion을, 뺄 때 그 역순을 재생해요. SwiftUI는 퇴장 Motion이 끝날 때까지 View를 남겨 둬요.

```swift
if isCardShown {
    CardView()
        .transition(.pulse(.slide))
}
```

### 재생할 때 값 정하기

Property 값에 `.variable("이름")`을 쓰고 `play(variables:)`로 값을 넘겨요.

```swift
Pulse(target: badgeTarget) {
    Motion(properties: [.scale(from: 1, to: .variable("selectedScale"))], easing: .spring(.quick))
}
.play(variables: ["selectedScale": 1.3])
```

### 동작 줄이기 따르기

기기의 동작 줄이기가 켜져 있으면 위치 · 크기 · 회전은 끝 상태로 바로 그리고 불투명도만 재생해요. ``PulseReduceMotion``으로 바꿀 수 있어요.
