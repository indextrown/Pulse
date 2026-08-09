---
title: Timeline 최초 진입 애니메이션 동기화
description: NavigationStack 진입 때 Timeline이 깜빡이거나 Target별 재생 시점이 어긋나는 원인과 해결 방식을 설명합니다.
---

# Timeline 최초 진입 애니메이션 동기화

`NavigationStack`으로 화면에 처음 진입할 때 Timeline이 이미 보였다가 사라지거나, 제목과 카드가 서로 다른 시점에 움직일 수 있었습니다. 같은 화면에서 Replay를 누르면 자연스럽게 재생됐기 때문에 Motion 정의보다 최초 표시와 재생을 연결하는 시점이 문제였습니다.

Pulse는 숨겨진 Target을 첫 프레임에 표시하지 않고, 화면 전환과 모든 Target의 준비가 끝난 뒤 Timeline을 한 시점에서 시작합니다.

## 증상

다음 조건에서 문제가 나타났습니다.

- `@PulseTarget(.hidden)`으로 선언한 Target을 `NavigationStack`의 목적지 화면에서 사용합니다.
- 목적지 화면의 `.task` 또는 `onAppear`에서 `Timeline.play()`를 호출합니다.
- Timeline이 제목, 카드, 목록처럼 여러 Target을 함께 재생합니다.

첫 진입에서는 다음 현상이 보였습니다.

- 완성된 View가 잠깐 보인 뒤 숨겨집니다.
- 진입 전환 중에 애니메이션 앞부분이 재생됩니다.
- 제목과 카드가 서로 다른 시점에 출발합니다.
- 같은 화면에서 Replay하면 정상적으로 보입니다.

## 원인

### `onAppear`는 첫 화면 표시보다 빠를 수 있습니다

`onAppear`와 `.task`는 View가 화면에 보일 준비를 시작했다는 신호입니다. 초기 숨김 상태가 실제 화면에 그려졌거나 `NavigationStack`의 전환이 끝났다는 뜻은 아닙니다.

이 시점에 Timeline을 바로 재생하면 SwiftUI가 초기 숨김 상태와 첫 애니메이션 상태를 같은 렌더링 작업에 합칠 수 있습니다. 목적지 화면은 전환 중이므로 사용자는 애니메이션 앞부분을 보지 못하고 중간 상태부터 보게 됩니다.

### Target마다 준비 시점이 달랐습니다

기존 재생기는 Target이 준비되는 즉시 해당 트랙을 시작했습니다. SwiftUI가 여러 View의 modifier와 `.task`를 처리하는 순서는 첫 진입마다 조금씩 달라질 수 있습니다.

그 결과 Timeline에 같은 시작 시각을 선언해도 각 Target은 서로 다른 실제 시각에 출발했습니다. Replay에서는 모든 Target이 이미 준비된 상태라 이 차이가 드러나지 않았습니다.

## 해결 방법

Pulse는 최초 재생을 두 단계로 동기화합니다.

### 1. 초기 숨김 상태를 먼저 표시합니다

`.pulseTarget(_:)`은 `.hidden` Target의 콘텐츠를 첫 렌더링부터 숨깁니다. 이후 활성화된 iOS 화면 전환이 끝날 때까지 기다리고, `CADisplayLink`로 두 번의 화면 갱신을 확인합니다.

이 과정은 초기 숨김 상태가 실제 화면에 반영되기 전에 재생이 시작되는 문제를 막습니다.

```text
View 생성
  → 초기 숨김 상태 적용
  → NavigationStack 화면 전환 완료
  → 두 번의 화면 갱신 확인
  → Target 준비 완료
```

### 2. 모든 Target을 같은 시점에 시작합니다

`Timeline.play()`는 Target별 트랙을 먼저 준비합니다. 하나라도 준비되지 않았다면 전체 Timeline을 시작하지 않습니다.

모든 Target이 준비되면 각 트랙을 시작값으로 초기화하고 같은 MainActor 실행 시점에서 재생합니다. Timeline의 `serial`, `parallel`, `stagger` 시간 관계는 이 공통 시작 시점을 기준으로 계산됩니다.

```text
제목 Target 준비 ─┐
카드 Target 준비 ─┼→ 모든 Target 준비 → 공통 시점에서 Timeline 시작
목록 Target 준비 ─┘
```

## 정상 동작 확인

수정한 뒤에는 첫 진입과 Replay에서 같은 순서로 보여야 합니다.

- 화면 전환 중에는 `.hidden` Target이 보이지 않습니다.
- 화면 전환이 끝난 뒤 Timeline이 처음부터 시작합니다.
- 같은 시작 시각을 가진 Target은 함께 움직입니다.
- `serial`과 `stagger`의 간격이 첫 진입과 Replay에서 같게 보입니다.
- 재생 중 Replay하면 이전 작업을 취소하고 새 Timeline만 실행합니다.

단위 테스트에서는 일부 Target만 준비된 상태에서 아무 트랙도 시작하지 않는지 확인합니다. 마지막 Target이 준비된 뒤에는 모든 트랙이 함께 시작해야 합니다.

## 구현 위치

- `PulseInitialPresentationBarrier`가 화면 전환과 화면 갱신을 기다립니다.
- `PulseTargetStorage`가 숨겨진 Target의 최초 재생 요청을 보관합니다.
- `PlaybackReadinessBarrier`가 Timeline에 연결된 모든 Target의 준비를 모읍니다.
- `MotionPlaybackSession`이 준비된 트랙을 같은 시점에서 시작합니다.

## 적용 범위

화면 전환 대기는 UIKit을 사용하는 iOS에서만 적용합니다. macOS를 포함한 다른 플랫폼은 초기 숨김 상태가 화면에 반영되도록 화면 갱신만 기다립니다.

이 동기화는 최초 표시가 `.hidden`인 Target에만 필요합니다. 이미 화면에 표시된 Target을 Replay할 때는 준비 과정을 다시 기다리지 않고 즉시 재생합니다.
