# ``Pulse``

이징 토큰으로 설명한 Motion을 SwiftUI View에서 재생해요.

## Overview

Pulse는 애니메이션의 속도감과 반동을 `Easing.spring(.quick)`, `Easing.bezier(.out)` 같은 이름으로 관리해요. 이 모듈은 PulseCore의 설명 값(`Motion`, `Pulse`, `Timeline`)을 SwiftUI View에 연결해 재생하고, PulseCore를 함께 내보내요.

`Motion`, `Pulse`, `Timeline` 같은 설명 값의 자세한 설명은 [PulseCore 문서](https://indextrown.github.io/Pulse/core/documentation/pulsecore/)에 있어요.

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
                .pulse(trigger: likeCount) {
                    AnimateEffect.bounce
                    Haptic.impact(.light)
                }
        }
    }
}
```

## Topics

### 시작하기

- <doc:GettingStarted>

### Target

- ``PulseTarget``

### 동작 줄이기

- ``PulseReduceMotion``
