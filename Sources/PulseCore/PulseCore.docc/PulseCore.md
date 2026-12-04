# ``PulseCore``

UI 프레임워크 없이 Motion을 설명하고 시간표를 계산하는 Pulse의 핵심 모듈이에요.

## Overview

PulseCore는 움직임을 값으로만 다뤄요. ``Easing``이 속도감을, ``Motion``이 한 구간의 속성 변화를, ``Pulse``가 Target 하나의 Motion 순서를, ``Timeline``이 여러 Pulse의 시간 관계를 설명해요. 이 값들은 SwiftUI나 UIKit을 참조하지 않아서 테스트하거나 JSON(``PulseSpec``)으로 주고받을 수 있어요.

재생할 때는 Compiler가 선언을 Target별 시간표로 바꾸고, 어떤 시각 `t`의 값을 같은 계산 하나로 구해요. 재생, 일시정지, 탐색은 모두 `t`를 만드는 방법만 달라요. SwiftUI에서 재생하려면 `Pulse` 모듈을 가져오세요. `Pulse` 모듈은 PulseCore를 함께 내보내요.

```swift
let entrance = Motion(
    properties: [.opacity(from: 0, to: 1), .translateY(from: 16, to: 0)],
    easing: .spring(.basic)
)

let pulse = Pulse(target: TargetID("hero-card")) {
    entrance
    Haptic.selection
}

let schedule = try pulse.makeSchedule()
```

## Topics

### 이징

- ``Easing``

### Motion

- ``Motion``
- ``MotionProperty``
- ``MotionValue``
- ``MotionValues``

### Pulse

- ``Pulse``
- ``TargetID``
- ``MotionBuilder``
- ``PulseContent``
- ``PulseStep``
- ``PlayCount``
- ``PlayDirection``
- ``InterruptionPolicy``

### Timeline

- ``Timeline``
- ``TimelineNode``
- ``TimelineBuilder``
- ``TimelineGroupKind``
- ``serial(_:)``
- ``parallel(_:)``
- ``stagger(interval:_:)``

### Preset

- ``AnimateTransition``
- ``AnimateEffect``

### 햅틱

- ``Haptic``
- ``PulseHaptic``

### 재생

- ``PulsePlayback``

### 시간표

- ``PulseSchedule``
- ``ResolvedMotion``
- ``PulseScheduleError``
- ``TimelineSchedule``
- ``ResolvedTimelineMotion``
- ``TimelineScheduleError``

### Pulse Spec

- ``PulseSpec``
