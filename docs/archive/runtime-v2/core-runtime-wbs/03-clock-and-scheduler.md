---
title: WBS-03 Clock과 Scheduler
description: 가상 시간으로 검증할 수 있는 Clock과 절대 Deadline 기반의 Session당 단일 Scheduler를 구현합니다.
---

# WBS-03 Clock과 Scheduler

## 요약

Target마다 상대 시간을 기다리는 현재 재생 방식을 하나의 Playback Session Task로 바꿉니다. Scheduler는 공통 Origin과 `PlaybackStartBatch.offset`으로 절대 Deadline을 계산하며, 앞 Event가 늦게 실행돼도 다음 Event의 기준 시각을 바꾸지 않습니다.

## 구현 결과

- 실제 시간 API를 감싼 Clock 계약과 수동으로 진행하는 Test Clock을 제공합니다.
- 한 Session은 Motion 수와 Target 수에 관계없이 Scheduler Task 하나만 만듭니다.
- 같은 Offset의 Motion은 한 번의 Wake-up에서 하나의 Batch로 전달됩니다.
- Cancel과 Replay 이후 오래된 Scheduler가 Event를 전달하지 않습니다.
- Scheduler 테스트는 `Task.sleep`과 실제 경과 시간을 사용하지 않습니다.

## 선행 작업

- [WBS-02 Playback Plan Compiler](02-playback-plan-compiler.md)

Scheduler는 `CompiledPlaybackPlan.startBatches`와 `totalDuration`을 직접 사용합니다. Compiler의 Batch와 정렬 계약이 확정되기 전에는 Scheduler 입력을 안정적으로 정의할 수 없습니다.

## 설계서 참조

- [Playback Session 상태 모델](../core-runtime-redesign-plan.md#playback-session-상태-모델)
- [Scheduler 설계](../core-runtime-redesign-plan.md#scheduler-설계)
- [실패와 취소 정책](../core-runtime-redesign-plan.md#실패와-취소-정책)

## 현재 구현과 문제점

`MotionPlaybackSession`은 Target별 `Task`를 만들고 각 Track 안에서 이전 Motion 종료 시각을 기준으로 다음 `waitTime`을 계산합니다.

```text
Target A → Task A → sleep(delay) → animate → sleep(duration)
Target B → Task B → sleep(delay) → animate → sleep(duration)
```

이 구조는 다음 문제를 만듭니다.

- Target 수에 따라 Task 수가 늘어납니다.
- 여러 Target이 같은 시각에 시작해도 서로 다른 Task에서 깨어납니다.
- 실제 Wake-up이 늦어지면 이후 상대 대기에 오차가 누적될 수 있습니다.
- 실제 시간을 기다리는 테스트가 느리고 경계 시점에서 불안정할 수 있습니다.

## 범위

- 시스템 Clock Adapter
- 수동 Test Clock
- Playback Session 상태 전이의 Scheduler 관련 부분
- 공통 Origin과 절대 Deadline 계산
- Session당 단일 Task
- Batch Event 전달
- Scheduler 취소와 종료
- 늦은 Wake-up과 이미 지난 Deadline 처리

## 범위 밖

- Target Binding과 Lease 획득
- Presentation 준비 대기
- SwiftUI 상태 변경
- Background 자동 Pause, Resume, Seek
- 여러 Session을 합치는 전역 Scheduler
- Frame별 직접 보간

## 기술 설계

### Clock 계약

Scheduler는 `ContinuousClock`을 직접 생성하지 않습니다. Swift `Clock`에 맞춘 내부 Adapter 또는 동일한 의미의 좁은 프로토콜을 주입받습니다.

개념 계약은 다음과 같습니다.

```swift
protocol PlaybackClock: Sendable {
    func now() async -> Duration
    func deadline(from origin: Duration, offset: Duration) -> Duration
    func sleep(until deadline: Duration) async throws
}
```

`PlaybackClock`은 Clock마다 다른 Instant 타입을 Scheduler에 전파하지 않고, Clock 인스턴스의 기준점부터 흐른 시간을 `Duration` 좌표로 표현합니다. 중요한 계약은 Scheduler가 다음 세 동작만 사용한다는 점입니다.

- 현재 단조 증가 시각 읽기
- Origin에 Duration Offset 더하기
- Deadline까지 취소 가능한 비동기 대기

벽시계 `Date`는 사용하지 않습니다. 사용자가 시스템 시간을 바꿔도 Motion 순서가 달라지지 않아야 합니다.

### System Clock

`SystemPlaybackClock`은 `ContinuousClock`을 사용합니다.

- `now`는 Session Origin을 정할 때 한 번 읽습니다.
- 각 Batch Deadline은 `origin + batch.offset`으로 계산합니다.
- 마지막 종료 Deadline은 `origin + plan.totalDuration`입니다.
- `sleep`이 Task 취소로 throw하면 Scheduler는 즉시 종료 경로로 이동합니다.

Clock 대기는 MainActor Thread를 막지 않습니다. Scheduler Task가 MainActor에서 만들어져도 `await` 중에는 다른 UI 작업이 실행될 수 있습니다.

### Test Clock

`TestPlaybackClock`은 테스트가 시간을 직접 진행합니다.

필요한 기능은 다음과 같습니다.

- 초기 시각 지정
- 대기 중인 Deadline 목록 관찰
- 원하는 Duration만큼 시간 진행
- 특정 Deadline까지 한 번에 진행
- 같은 Deadline의 대기자를 선언 순서대로 깨우기
- 취소된 대기 제거

Test Clock은 Scheduler와 테스트 사이의 경쟁을 피해야 합니다. 테스트는 Clock을 진행한 뒤 Scheduler가 해당 Continuation을 처리할 수 있도록 명시적인 동기화 지점을 사용합니다. 임의의 몇 밀리초 `Task.sleep`으로 처리 완료를 추정하지 않습니다.

### Scheduler 입력과 출력

Scheduler 입력은 다음 값입니다.

- `CompiledPlaybackPlan`
- Clock
- Session 유효성 확인 Closure 또는 Session Handle
- Batch를 전달할 Renderer Port
- 종료를 전달할 Completion Port

Scheduler는 Target Store를 직접 보관하거나 수정하지 않습니다. 출력은 다음 세 Event로 제한합니다.

```text
started(origin)
render(startBatch)
finished
```

취소와 실패는 Completion Port에 종료 이유로 전달합니다. SwiftUI Animation 생성은 WBS-06 Renderer가 담당합니다.

### Session 상태

Scheduler가 관여하는 상태는 다음과 같습니다.

```text
scheduled
  → running
  → finished

scheduled / running
  → cancelled
```

- Scheduler Task를 만들기 전 상태는 WBS-04 Session이 관리합니다.
- 첫 Batch를 Renderer에 전달하기 직전에 `running`으로 바꿉니다.
- 마지막 종료 Deadline과 정리를 마치면 `finished`로 바꿉니다.
- Cancel은 여러 번 호출해도 결과가 같은 멱등 연산이어야 합니다.
- 종료 상태에서 Batch를 전달하지 않습니다.

### 절대 Deadline 실행

핵심 Loop는 다음 순서를 따릅니다.

```text
origin = clock.now

for batch in plan.startBatches:
    deadline = origin + batch.offset
    sleep(until: deadline)
    validateSession()
    render(batch)

sleep(until: origin + plan.totalDuration)
validateSession()
finish()
```

첫 Batch Offset이 0이면 Clock 대기를 생략하고 같은 Scheduler Turn에서 전달할 수 있습니다. 하지만 Session과 Lease 유효성 검사는 생략하지 않습니다.

### 하나의 Task

`PlaybackScheduler`는 Session마다 Task 하나만 소유합니다. Batch 또는 Target마다 자식 Task를 만들지 않습니다.

- Task 생성: Session이 `scheduled` 상태로 전이할 때 한 번
- Task 보관: Session 내부 또는 Session이 소유한 Scheduler Handle
- Task 취소: Session 전체 취소 또는 유효한 Target이 하나도 없을 때
- Task 해제: `finished`, `cancelled`, `failed` 정리 시점

Task 수 검증을 위해 내부 Task Factory 또는 계측 Hook을 주입할 수 있습니다. 계측 Hook은 테스트 전용이며 공개 API로 노출하지 않습니다.

### 같은 Offset Batch

Compiler가 같은 Offset Motion을 하나의 `PlaybackStartBatch`로 묶습니다. Scheduler는 Batch 내부 Motion을 다시 나누지 않습니다.

- 같은 Offset에서 Clock은 한 번만 깨어납니다.
- Scheduler는 Batch를 한 번만 Renderer에 전달합니다.
- Batch 안의 선언 순서는 Compiler가 보존합니다.
- MainActor에서 실제 상태를 함께 쓰는 책임은 Renderer가 갖습니다.

### 늦은 Wake-up

Clock이 Deadline보다 늦게 Scheduler를 깨우면 해당 Batch를 즉시 전달합니다. 다음 Deadline은 실제 전달 완료 시각이 아니라 원래 Origin에서 다시 계산합니다.

예를 들어 Offset `0.1`, `0.2`, `0.3`인 Batch가 있고 첫 Wake-up이 `0.15`에 발생해도 다음 Deadline은 `0.25`가 아니라 `origin + 0.2`입니다.

여러 Deadline이 이미 지났다면 Scheduler는 Batch를 Offset과 선언 순서대로 처리합니다. 현재 범위에서는 지난 Batch를 건너뛰거나 중간 진행률로 Seek하지 않습니다.

### 마지막 종료 시점

SwiftUI `withAnimation`은 호출 즉시 End Value를 상태에 기록하고 시각적 보간을 시스템에 맡깁니다. 따라서 마지막 Batch를 전달한 시점과 사용자가 보는 Animation 종료 시점은 다를 수 있습니다.

Session은 `plan.totalDuration` Deadline까지 `isPlaying == true`를 유지합니다. 종료 Deadline에 도달하면 유효성을 다시 확인한 뒤 `finished`로 전이합니다.

### 취소

Session Cancel은 다음 순서를 지킵니다.

1. Session 상태를 `cancelled`로 바꿉니다.
2. Scheduler Task를 취소합니다.
3. Clock 대기를 중단합니다.
4. 이후 Batch 전달을 막습니다.
5. Completion을 한 번만 전달합니다.
6. Session이 소유한 참조를 정리합니다.

Task 취소와 Batch 전달이 같은 시점에 경쟁하더라도 Renderer 호출 직전에 Session 유효성을 다시 확인합니다.

### Replay와 Generation

WBS-04가 Replay 시 새 Session ID와 Generation을 발급합니다. Scheduler는 시작할 때 받은 Generation을 보관하고 다음 경계마다 확인합니다.

- Clock 대기에서 깨어난 직후
- Renderer에 Batch를 전달하기 직전
- 마지막 Deadline 뒤 Finish하기 직전

이전 Generation이면 종료합니다. Scheduler의 Generation 확인과 Renderer의 Lease 확인을 둘 다 사용해 오래된 상태 쓰기를 이중으로 차단합니다.

### Background 정책

첫 Runtime은 현재 동작을 유지합니다.

- Background 진입으로 Session을 자동 Pause하지 않습니다.
- Foreground 복귀 시 지난 Deadline의 Batch를 시간순으로 처리합니다.
- `resume`, `seek`, `reverse`를 추가하지 않습니다.
- 실제 제품 요구가 확인되면 별도 Work Package에서 앱 생명주기 정책을 설계합니다.

## 예상 파일 변경

### 추가

- `Sources/Pulse/Runtime/PlaybackClock.swift`
- `Sources/Pulse/Runtime/SystemPlaybackClock.swift`
- `Sources/Pulse/Runtime/PlaybackScheduler.swift`
- `Sources/Pulse/Runtime/PlaybackSchedulerHandle.swift`
- `Tests/PulseTests/TestPlaybackClock.swift`
- `Tests/PulseTests/PlaybackSchedulerTests.swift`

### 수정

- WBS-02의 `CompiledPlaybackPlan`과 Start Batch 타입: Scheduler가 필요한 최소 접근 범위를 확정합니다.
- Runtime V2 진입점: Scheduler Factory를 주입합니다.

### 삭제

없습니다. `MotionPlaybackSession`의 Target별 Task는 WBS-08에서 제거합니다.

## 구현 체크리스트

- [x] Clock의 최소 계약을 정의합니다.
- [x] `ContinuousClock` 기반 System Adapter를 구현합니다.
- [x] 수동으로 진행할 수 있는 Test Clock을 구현합니다.
- [x] Start Batch 절대 Deadline Loop를 구현합니다.
- [x] Session당 Task 하나만 생성하도록 Scheduler Handle을 구현합니다.
- [x] 늦은 Wake-up과 이미 지난 Deadline 정책을 구현합니다.
- [x] 마지막 `totalDuration` Deadline에서 Finish합니다.
- [x] Cancel과 Session 유효성 검증을 모든 await 경계에 연결합니다.
- [x] Task와 Continuation 정리 경로를 구현합니다.

## 검증 체크리스트

- [x] Origin 전에는 Batch를 실행하지 않습니다.
- [x] Offset Deadline에 정확한 Batch를 실행합니다.
- [x] Offset 0 Batch를 불필요한 실제 대기 없이 실행합니다.
- [x] 같은 Offset Motion을 한 번의 Renderer 호출로 전달합니다.
- [x] 첫 Wake-up이 늦어도 다음 Deadline은 밀리지 않습니다.
- [x] `totalDuration` 전에는 Scheduler가 종료되지 않습니다.
- [x] 마지막 Deadline 뒤 Scheduler를 한 번만 종료합니다.
- [x] Cancel 뒤 Clock을 진행해도 Batch를 전달하지 않습니다.
- [x] 유효성을 잃은 Scheduler가 Batch를 전달하지 않습니다.
- [x] Motion 10,000개와 Target 1,000개에서도 Scheduler Task는 Session당 하나입니다.
- [x] 테스트가 실제 `Task.sleep`으로 시간을 기다리지 않습니다.

## 구현 결과와 검증 근거

- `PlaybackClock`은 시스템 Clock의 구체 Instant 타입 대신 단조 증가하는 `Duration` 좌표만 노출합니다.
- `SystemPlaybackClock`은 `ContinuousClock`의 기준 Instant를 보관하고 시스템 시각 변경과 무관한 Deadline을 만듭니다.
- `PlaybackScheduler`와 Handle, Control은 `@MainActor`에 격리되며 Session마다 Scheduler Task 하나만 소유합니다.
- Scheduler는 시작할 때 Origin을 한 번 읽고 모든 Batch와 종료 시점을 `origin + offset`으로 계산합니다.
- `TestPlaybackClock`은 Continuation을 직접 관리해 실제 시간을 기다리지 않고 Deadline 도달, 늦은 Wake-up과 취소를 재현합니다.
- `PlaybackSchedulerTests`는 절대 Deadline, Offset 0, 같은 Offset Batch, 늦은 Wake-up, 취소, Session 무효화, Clock 실패와 빈 Plan을 검증합니다.
- Motion 10,000개와 Target 1,000개를 포함한 Plan에서도 생성되는 Scheduler Task가 하나임을 검증합니다.
- Debug와 Release에서 전체 75개 테스트가 통과합니다.

## 완료 조건

- Scheduler의 모든 시간 테스트를 Test Clock으로 결정론적으로 실행합니다.
- 모든 Deadline이 하나의 Origin을 기준으로 계산됩니다.
- Motion 수와 Target 수에 관계없이 Session당 Scheduler Task가 하나입니다.
- Cancel과 Replay 뒤 오래된 Scheduler Event가 Renderer에 도달하지 않습니다.
- Scheduler가 SwiftUI, Target Store, Timeline 관계를 알지 않습니다.

## 롤백

Runtime V2 Feature Switch가 꺼져 있는 동안 새 Clock과 Scheduler는 기존 재생에 영향을 주지 않습니다. 회귀가 확인되면 V2 연결을 끊고 새 Scheduler 테스트와 코드는 격리된 상태로 유지하거나 해당 PR만 되돌립니다.

## 미결정 사항

- Swift 표준 `Clock`의 구체 Instant 타입을 Runtime 전체에 전파하지 않고 좁은 `PlaybackClock` Adapter를 사용하기로 결정했습니다. Scheduler와 Test Clock은 같은 `Duration` 좌표 계약을 공유합니다.
- Background 복귀 시 지난 Batch가 많은 경우의 시각적 정책은 현재 동작을 고정한 뒤 별도 기능 요구가 생길 때 결정합니다.
- Clock 대기의 tolerance 값은 기본 동작과 전력·정확도 계측 전에는 별도 최적화하지 않습니다.
