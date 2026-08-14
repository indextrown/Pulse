---
title: Timeline 최초 진입 애니메이션 동기화
description: NavigationStack 최초 진입에서 Timeline 앞부분이 보이지 않는 원인과 Presentation Start 정책을 설명합니다.
---

# Timeline 최초 진입 애니메이션 동기화

`NavigationStack`으로 Timeline 화면에 진입할 때 실기기에서 검은 화면이 먼저 보이고 제목과 콘텐츠가 뒤늦게 나타나는 문제가 있었습니다. 같은 화면에서 Replay하면 자연스럽게 재생됐습니다.

Motion 정의나 SwiftUI 렌더링 시간이 느린 문제가 아니었습니다. 최초 재생이 Navigation Push 안에서 너무 늦게 시작돼, 사용자가 화면을 보기 전에 애니메이션 앞부분이 소비되는 것이 원인이었습니다.

## 증상

다음 조건에서 문제가 나타났습니다.

- 목적지 화면이 `@PulseTarget(.hidden)`을 사용합니다.
- 목적지의 `onAppear`에서 `Timeline.play()`를 호출합니다.
- 첫 Motion이 `opacity`나 `translateY`로 콘텐츠를 나타냅니다.
- Simulator에서는 자연스럽지만 실제 기기에서는 콘텐츠가 늦게 나타납니다.
- 같은 화면에서 Replay하면 정상적으로 보입니다.

## 실기기 계측 결과

iPhone 15 Pro Max에서 Instruments와 Signpost로 Navigation Push와 첫 Scheduler Batch를 비교했습니다.

| 진입 | Navigation Push 시작 후 첫 Motion 시작 |
| --- | ---: |
| 1차 | 약 37.6ms |
| 2차 | 약 34.2ms |
| 3차 | 약 37.7ms |
| 4차 | 약 35.6ms |

첫 제목 Motion의 재생 시간은 약 0.20초였습니다. Motion이 Push 시작 후 약 35ms 뒤에 실행되면 Navigation 전환과 목적지 합성 중에 앞부분이 지나갑니다. Replay에는 Container Transition이 없으므로 같은 지연이 나타나지 않았습니다.

문제 Push 구간에서는 장시간 SwiftUI Update, Hang, Animation Hitch가 확인되지 않았습니다. Target Prime도 Push 시작 전에 끝났습니다. 따라서 원인은 CPU 부하나 Prime 비용이 아니라 Presentation 시작 신호였습니다.

## 기존 방식의 문제

기존 V2 Presentation Gate는 다음 순서로 시작했습니다.

```text
Target Mount
  → 다음 CADisplayLink Callback 대기
  → Target Ready
  → Scheduler 시작
```

`CADisplayLink`는 화면 주사율에 맞춰 작업할 수 있게 해주는 신호입니다. Navigation 목적지의 콘텐츠가 사용자에게 보이기 시작했다는 의미는 아닙니다.

기다리는 Frame 수를 늘려도 Navigation 전환 내부에서 시작 시점만 더 늦어졌습니다. 반대로 모든 화면에서 대기를 제거하면 Root View나 조건부 View 삽입에서 Prime 시작값과 첫 Motion 끝값이 같은 렌더링 작업에 합쳐질 수 있습니다.

## 해결 방식

Pulse는 초기 상태 준비와 재생 시작 정책을 분리합니다.

### 1. 초기 상태를 먼저 Prime합니다

Runtime은 Binding과 Lease를 검증한 뒤 첫 Motion의 모든 시작값을 Animation 없이 적용합니다.

```text
opacity     0
scale       0.9
translateY  8
```

`.hidden` Target은 Store 생성 시점부터 `opacity: 0`이므로 완성 상태가 먼저 나타나지 않습니다.

### 2. 현재 Presentation 환경에 맞는 시작 경계를 선택합니다

```text
Presentation Batch
  ├─ 활성 Container Transition 있음
  │    └─ Transition의 alongside 구간에서 시작
  ├─ 활성 Transition 없음
  │    └─ 다음 Frame Boundary 뒤 시작
  └─ 이미 Ready인 Replay
       └─ 즉시 시작
```

iOS에서는 표시 Batch당 한 번 활성 `UIViewControllerTransitionCoordinator`를 찾습니다. Coordinator가 있으면 `animate(alongsideTransition:completion:)`의 animation 구간을 시작 신호로 사용합니다. Navigation 전환 완료는 기다리지 않습니다.

SwiftUI의 `onAppear`가 UIKit의 전환 생성보다 먼저 호출될 수 있으므로 즉시 확인한 뒤 다음 Main RunLoop 기회에서 한 번 더 확인합니다. 활성 전환이 없을 때만 기존 공유 `CADisplayLink` 경로를 사용합니다.

### 3. 같은 Batch의 Target을 함께 시작합니다

제목, 카드, 목록 Target은 각각 Transition이나 DisplayLink를 만들지 않습니다. 같은 표시 주기의 Target을 하나의 Batch로 묶고 하나의 시작 결정을 공유합니다.

```text
제목 Target ─┐
카드 Target ─┼→ Presentation Start → 공통 Scheduler Origin
목록 Target ─┘
```

## 사용자가 바꿔야 하는 코드

공개 DSL은 바뀌지 않습니다.

```swift
@PulseTarget(.hidden)
private var titleTarget

Text("Timeline Playback")
    .pulseTarget(titleTarget)
    .onAppear {
        timeline.play()
    }
```

사용자가 Navigation 여부, Frame 수, 지연 시간을 지정하지 않습니다. SwiftUI Adapter와 Presentation Gate가 내부에서 시작 경계를 선택합니다.

## 구현 위치

- `SwiftUIContainerTransitionProvider`: 활성 iOS Container Transition의 시작 구간을 제공합니다.
- `SwiftUIFrameBoundaryProvider`: 활성 전환이 없을 때 다음 화면 갱신을 제공합니다.
- `SwiftUIPresentationGate`: 같은 표시 주기의 Target을 Batch로 묶고 시작 정책을 선택합니다.
- `PlaybackRuntime`: 모든 Target이 Ready가 되면 하나의 Scheduler Origin으로 재생합니다.
- `SwiftUITargetStore`: `.hidden` 초기값과 Mount별 Presentation 상태를 보관합니다.

## 회귀 확인

실기기 Debug와 Release에서 다음 항목을 확인합니다.

- Timeline Preview에 두 번 진입합니다.
- Success Timeline에 두 번 진입합니다.
- 각 화면에서 Replay를 두 번 실행합니다.
- 뒤로 이동한 뒤 다시 진입합니다.
- 첫 진입에서 검은 정지 화면이나 완성 상태 Flash가 없는지 확인합니다.
- 제목, 카드, 목록이 선언한 `serial`, `parallel`, `stagger` 순서를 유지하는지 확인합니다.
- Replay가 첫 진입과 같은 Property 순서를 사용하는지 확인합니다.

## 사용하지 않는 해결책

- `refreshCount`를 0, 1, 2로 화면마다 조절하지 않습니다.
- `DispatchQueue.main.asyncAfter`로 Navigation Duration을 추측하지 않습니다.
- 모든 화면에서 Frame 대기를 제거하지 않습니다.
- Navigation 전환 완료까지 콘텐츠를 숨기지 않습니다.
- Target마다 ViewController Tree나 Transition Coordinator를 탐색하지 않습니다.
