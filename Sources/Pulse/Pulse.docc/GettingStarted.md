# Pulse로 SwiftUI View 움직이기

View 하나에 Motion을 붙이는 방법부터 여러 View를 한 시간표로 묶는 방법까지 순서대로 알아봐요.

## Overview

`Motion`과 `Pulse`는 움직임의 설명 값이라 어느 View를 움직일지 몰라요. **Target**은 "이 움직임을 어느 View에 그릴지" 가리키는 이름표예요. View 하나가 알아서 움직이면 modifier가 Target을 안에서 만들어 감추고, 버튼에서 재생하거나 멈추려면 Target을 직접 선언해요. `if`로 넣고 빼는 View에는 Target 없이 Transition을 써요.

### View 하나에 Motion 붙이기

`pulse(_:trigger:playsOnAppear:target:motions:)`는 `trigger` 값이 바뀔 때마다 블록 안의 Motion을 선언 순서대로 재생해요. 나타날 때 재생하려면 `pulseOnAppear(target:motions:)`를 써요. 첫 body부터 첫 Motion의 시작값으로 그려요.

```swift
CardView()
    .pulseOnAppear {
        AnimateTransition.slide
    }
```

### Target을 선언하고 직접 재생하기

``PulseTarget``을 선언하고 `pulseTarget(_:)`으로 View에 연결한 뒤, Target에 `play`를 요청해요. `play`는 재생 핸들 `PulsePlayback`을 돌려줘요. 여러 Target을 한 시간표로 묶을 때는 `Timeline`과 `Pulse(target:)`을 써요.

```swift
struct HeroCard: View {
    @PulseTarget private var card

    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .pulseTarget(card)
            .onTapGesture {
                card.play(playCount: 2, direction: .alternate) {
                    Motion(properties: [.scale(from: 1, to: 1.1)], easing: .bezier(.ease), duration: 0.2)
                }
                .onCompletion { state in
                    print("끝났어요: \(state)")
                }
            }
    }
}
```

Preset은 이름만 넘겨요: `card.play(.bounce)`, `card.play(.slide.reversed)`.

modifier로 재생하면서 밖에서 멈추거나 상태를 보려면 Target을 `target:`으로 넘겨요.

```swift
CardView()
    .pulse(trigger: likeCount, target: card) { AnimateEffect.bounce }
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

Property 값에 `.variable("이름")`을 쓰고 `variables:`로 값을 넘겨요.

```swift
badge.play(variables: ["selectedScale": 1.3]) {
    Motion(properties: [.scale(from: 1, to: .variable("selectedScale"))], easing: .spring(.quick))
}
```

### 동작 줄이기 따르기

기기의 동작 줄이기가 켜져 있으면 위치 · 크기 · 회전은 끝 상태로 바로 그리고 불투명도만 재생해요. ``PulseReduceMotion``으로 바꿀 수 있어요.
