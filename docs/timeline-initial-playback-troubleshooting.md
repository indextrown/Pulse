---
title: Timeline 최초 진입 애니메이션 동기화
description: NavigationStack 진입 때 Timeline이 깜빡이거나 Target별 재생 시점이 어긋나던 원인과, 원점 규칙으로 재생 시작 시각을 정하는 방식을 설명합니다.
---

# Timeline 최초 진입 애니메이션 동기화

`NavigationStack`으로 화면에 처음 진입할 때 Timeline이 이미 보였다가 사라지거나, 제목과 카드가 서로 다른 시점에 움직일 수 있었습니다. 같은 화면에서 Replay를 누르면 자연스럽게 재생됐기 때문에 Motion 정의보다 "재생을 언제 시작하는가"가 문제였습니다.

Pulse는 재생 시각을 화면에 실제로 그려진 프레임의 시각으로만 셉니다. 모든 Target이 시작 상태로 그려지고 화면 갱신이 안정된 프레임을 재생의 원점(t = 0)으로 잡고, 그 뒤로는 프레임마다 시간표에서 값을 계산해 그립니다. 이 규칙을 원점 규칙이라고 부릅니다.

## 증상

다음 조건에서 문제가 나타났습니다.

- `@PulseTarget(.hidden)`으로 선언한 Target을 `NavigationStack`의 목적지 화면에서 사용합니다.
- 목적지 화면의 `.task` 또는 `onAppear`에서 `Timeline.play()`를 호출합니다.
- Timeline이 제목, 카드, 목록처럼 여러 Target을 함께 재생합니다.

첫 진입에서는 다음 현상이 보였습니다.

- 완성된 View가 잠깐 보인 뒤 숨겨집니다.
- 진입 전환 중에 애니메이션 앞부분이 건너뛰어집니다.
- 제목과 카드가 서로 다른 시점에 출발합니다.
- 같은 화면에서 Replay하면 정상적으로 보입니다.

## 원인

### `onAppear`는 첫 화면 표시보다 빠를 수 있습니다

`onAppear`와 `.task`는 View가 화면에 보일 준비를 시작했다는 신호입니다. 초기 숨김 상태가 실제 화면에 그려졌거나 첫 프레임이 표시됐다는 뜻은 아닙니다.

이 시점의 벽시계 시각을 재생 시작으로 삼으면, 첫 프레임이 늦게 그려지는 동안에도 시간이 흐릅니다. 사용자는 애니메이션 앞부분을 보지 못하고 중간 상태부터 보게 됩니다.

### Target마다 준비 시점이 달랐습니다

이전 런타임은 Target이 준비되는 즉시 해당 트랙을 시작하거나, UIKit 화면 전환 상태를 추측해 기다렸습니다. SwiftUI가 여러 View를 처리하는 순서와 전환 종류(Push, Sheet, Zoom, Tab)에 따라 결과가 달라졌습니다.

## 지금 동작: 원점 규칙

`.pulseTarget(_:)`은 Target마다 `TimelineView(.animation(paused:))`를 둡니다. 재생 중에는 화면이 갱신될 때마다 프레임 시각을 받아 값을 계산하고, 재생 중이 아니면 프레임 공급을 멈추고 마지막 값을 그립니다.

### 1. 재생 전에는 시작 상태를 그립니다

- `@PulseTarget(.hidden)` Target은 첫 body부터 opacity 0으로 그립니다. 완성된 View가 먼저 보이지 않습니다.
- `play()`를 부르면 재생은 `armed` 상태로 시작합니다. 원점 전까지 각 Target은 첫 Motion의 시작값을 그립니다.

### 2. 원점은 실제 프레임으로 정합니다

```text
play() → armed: 시작값을 그림
  → 그때 마운트된 모든 Target이 시작 상태로 한 번 이상 그려짐
  → 프레임 간격 25ms 이하가 2번 이어진 프레임 = 원점(t = 0), running
     (모두 그려진 뒤 250ms가 지나면 간격과 상관없이 시작)
  → 원점 이후: t += min(프레임 간격, 1/30초)
  → Spring 잔여 진동까지 끝나면 finished
```

- 원점에 필요한 Target은 `play()`를 부를 때 마운트돼 있던 Target입니다. 원점 전에 사라진 Target은 기다리지 않습니다.
- 같은 화면 갱신이라도 Target마다 받는 프레임 시각이 조금 다를 수 있어서, 2ms 이내 프레임은 한 프레임으로 묶습니다. 그래서 같은 시작 시각의 Target은 같은 프레임에 출발합니다.
- 원점 이후 한 프레임에 더하는 시간은 1/30초를 넘지 않습니다. 프레임이 끊겨도 애니메이션 중간을 건너뛰지 않고 이어서 그립니다.
- Push 중에는 전환이 움직이기 시작하면 프레임 간격이 안정되므로, 콘텐츠 애니메이션은 전환과 겹쳐 시작합니다. 전환이 끝난 뒤 시작하는 옵션은 없습니다.

이 규칙은 화면 종류나 UIKit 상태를 보지 않아서 iOS와 macOS가 같은 코드를 씁니다. macOS의 프레임 간격 특성은 아직 측정하지 않았습니다.

### 3. 같은 Target은 최신 재생 하나만 그립니다

Target마다 재생 슬롯이 하나 있습니다. 같은 Target을 다시 재생하면 새 재생이 슬롯을 가져가고, 이전 재생은 다음 프레임부터 그 Target을 그리지 않습니다. 모든 Target을 빼앗긴 재생은 취소됩니다.

## 정상 동작 확인

첫 진입과 Replay에서 같은 순서로 보여야 합니다.

- 화면 전환 중에도 `.hidden` Target의 완성 상태가 먼저 보이지 않습니다.
- 시작 상태가 한 프레임 이상 보인 뒤 Timeline이 처음부터 재생됩니다.
- 같은 시작 시각을 가진 Target은 같은 프레임에 움직입니다.
- `serial`과 `stagger`의 간격이 첫 진입과 Replay에서 같게 보입니다.
- 재생 중 Replay하면 이전 재생을 멈추고 새 Timeline만 그립니다.

데모 앱의 Core v3 Spike 화면(Push, Zoom 전환, Sheet, Tab 전환, 조건부 삽입)은 화면 위쪽에 탭 이후 시간과 재생 시각 `t`를 노란 글자로 표시합니다. 녹화해서 프레임마다 읽는 방법은 `Demo/PulseDemo/SpikeTools/README.md`에 있습니다.

## 구현 위치

- `OriginRule`(PulseCore): 25ms · 2번 · 250ms · 1/30초 · 2ms 상수입니다.
- `PulsePlayback`(PulseCore): 원점 판정, 시간 누적, pause · resume · seek · cancel을 맡는 재생 상태입니다. `play()`가 돌려주는 핸들이기도 합니다.
- `PlaybackCoordinator`(PulseCore): Target마다 재생 슬롯 하나를 둡니다.
- `PulseTargetModifier`(`Sources/Pulse/SwiftUI/View+PulseTarget.swift`): Target마다 `TimelineView`로 프레임 시각을 받아 값을 그립니다.

## 알려진 한계

- 원점 규칙은 프레임 간격이 안정되는 것을 "화면이 실제로 그려지기 시작했다"의 대리 신호로 쓰는 휴리스틱입니다. 같은 화면 안에서 콘텐츠를 조건부로 삽입하면 원점이 약 160ms 늦어질 수 있습니다.
- 화면 갱신이 30Hz로 떨어지면 33.3ms 간격이 25ms 기준을 넘어 안정 프레임이 쌓이지 않고, 250ms 상한으로만 원점이 열립니다. 첫 프레임 뒤 약 267ms(8프레임)이고, `OriginRuleTests`의 30Hz Fixture가 이 동작을 고정합니다. iPhone 15 Pro Max(iOS 26.3)에서는 30Hz를 만들지 못했습니다. 저전력 모드에서도 간격이 16~17ms였고, 데모의 30Hz `CADisplayLink` 힌트는 그 링크만 33.3ms 간격을 받고 Target의 `TimelineView(.animation)`은 16.7ms 간격 그대로였습니다. 측정 방법과 결과는 [성능 측정 테크 스펙](03_performance-measurement/tech-spec.md)에 있습니다.
- 상수 값의 근거와 남은 검증은 [Core v3 다시 짓기 테크 스펙](01_core-v3-rebuild/tech-spec.md)에 있습니다.
