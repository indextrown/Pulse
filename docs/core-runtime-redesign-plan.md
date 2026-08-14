---
title: Pulse Core Runtime Redesign Plan
description: 공개 DSL을 유지하면서 Pulse의 컴파일, 스케줄링, Target 준비, SwiftUI 재생 코어를 다시 설계하는 구현 계획
---

# Pulse Core Runtime Redesign Plan

## 문서의 목적

이 문서는 Pulse의 공개 DSL을 유지하면서 내부 재생 코어를 다시 구현하기 위한 설계 계약입니다.

현재 런타임은 `Pulse`, `Timeline`, `PulseTarget`, SwiftUI 재생을 단계적으로 연결하며 만들어졌습니다. 기능은 동작하지만 Timeline 해석, Target 준비, 화면 전환 대기, 프레임 동기화, Task 예약, SwiftUI 상태 갱신 책임이 서로 가까이 결합되어 있습니다. 새로운 기능을 추가하기 전에 내부 책임과 데이터 흐름을 다시 나눕니다.

이번 문서 작업에서는 런타임 코드를 삭제하거나 수정하지 않습니다. 구현 단계에서는 이 문서가 정한 순서에 따라 새 코어를 병렬로 만든 뒤, 동작과 성능을 검증하고 기존 런타임을 제거합니다.

관련 작업은 [GitHub Issue #1](https://github.com/indextrown/Pulse/issues/1)에서 추적합니다.

## 이번 재설계가 만드는 결과

재설계가 끝나면 다음 조건을 만족해야 합니다.

- 기존 `Easing → Motion → Pulse → Timeline` DSL을 그대로 사용합니다.
- `@PulseTarget`, `.pulseTarget(_:)`, `Pulse.play()`, `Timeline.play()` 호출 형태를 유지합니다.
- 같은 DSL은 실행할 때마다 같은 절대 시간표로 컴파일됩니다.
- Timeline 충돌 검사는 Motion 수에 비례해 증가합니다.
- 하나의 Playback Session은 하나의 Scheduler Task만 사용합니다.
- 모든 재생 시점은 단조 증가 시계의 공통 시작 시각을 기준으로 계산합니다.
- 여러 Target이 같은 시점에 시작하면 한 MainActor 실행 구간에서 함께 시작합니다.
- 최초 표시 준비는 Target마다 화면 전환과 프레임을 따로 기다리지 않습니다.
- 취소된 Session과 이전 Replay는 더 이상 Target 값을 쓸 수 없습니다.
- Core Compiler와 Scheduler는 실제 시간과 SwiftUI 없이 테스트할 수 있습니다.
- SwiftUI는 Motion 경계에서만 상태를 쓰고, 프레임 보간은 시스템 Animation에 맡깁니다.

## 범위

### 포함하는 범위

- 공개 DSL과 내부 런타임의 경계 정의
- Pulse와 Timeline의 검증·컴파일 구조
- Target Binding과 생명주기
- 최초 표시 준비와 프레임 동기화
- 절대 시각 기반 Scheduler
- 취소, Replay, Target 해제 정책
- SwiftUI Renderer와 상태 갱신 정책
- 시간복잡도와 Task 수 목표
- 결정론적 테스트와 성능 Benchmark
- Legacy 런타임 제거 순서와 롤백 기준

### 포함하지 않는 범위

- Easing Token 이름과 수치 변경
- 새로운 Motion Property 추가
- `pause`, `resume`, `seek`, `reverse` 추가
- UIKit Renderer 구현
- Android, Web Runtime 구현
- Haptic과 Pulse Spec 구현
- AnimateEffect Preset 확장
- 공개 DSL의 문법 변경

이 항목들은 새 코어가 현재 기능을 안정적으로 재현한 뒤 별도 이슈에서 다룹니다.

## 공개 DSL 보존 계약

내부 구현을 다시 만들더라도 사용자는 기존과 같은 방식으로 Motion과 Timeline을 선언해야 합니다.

### Easing과 Motion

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

보존할 계약은 다음과 같습니다.

- Motion은 Target을 참조하지 않는 값입니다.
- 같은 Motion 안의 Property는 동시에 변합니다.
- 여러 Motion은 Pulse 안에서 선언한 순서대로 이어집니다.
- Bezier Motion은 명시한 `duration`을 사용합니다.
- Spring Motion은 `duration`이 없으면 Token의 기본 재생 시간을 사용합니다.
- `delay`는 해당 Motion이 시작되기 전에 적용합니다.

### Pulse

```swift
Pulse(target: cardTarget) {
    entrance
    settle
}
.play()
```

보존할 계약은 다음과 같습니다.

- Pulse는 하나의 Target과 순서가 있는 Motion을 연결합니다.
- 같은 Target에서 다시 재생하면 이전 재생을 취소하고 처음부터 시작합니다.
- 첫 Motion의 시작값을 Animation 없이 적용한 뒤 끝값을 Animation으로 적용합니다.
- Target이 해제됐다면 남은 Motion을 실행하지 않습니다.

### Timeline

```swift
Timeline {
    serial {
        Pulse(target: titleTarget) {
            titleEntrance
        }

        parallel {
            Pulse(target: cardTarget) {
                cardEntrance
            }

            Pulse(target: actionTarget) {
                actionEntrance
            }
        }

        stagger(interval: 0.08) {
            firstItemPulse
            secondItemPulse
            thirdItemPulse
        }
    }
}
.play()
```

보존할 계약은 다음과 같습니다.

- `serial`은 앞 요소의 전체 시간이 끝난 뒤 다음 요소를 시작합니다.
- `parallel`은 모든 자식 요소를 같은 시점에 시작합니다.
- `stagger`는 자식 선언 순서에 따라 시작 시점을 일정하게 늦춥니다.
- 세 관계는 제한 없이 중첩할 수 있습니다.
- 같은 Target의 실제 Motion 시간 구간이 겹치면 컴파일을 거절합니다.
- 끝나는 시각과 다음 시작 시각이 같으면 충돌하지 않습니다.
- 여러 Target의 시작 시각이 같으면 같은 재생 기준 시각을 공유합니다.

### Target

```swift
@PulseTarget(.hidden)
private var cardTarget

CardView()
    .pulseTarget(cardTarget)
```

보존할 계약은 다음과 같습니다.

- `PulseTarget`은 View가 아니라 Pulse와 View를 연결하는 상태 핸들입니다.
- `.visible` Target은 Identity 값으로 시작합니다.
- `.hidden` Target은 첫 표시부터 Opacity가 0입니다.
- Scale과 위치의 시작값은 Target 선언이 아니라 첫 Motion이 소유합니다.
- `cancel()`은 아직 실행하지 않은 Motion을 멈추고 현재 값을 유지합니다.
- `isPlaying`은 현재 Target을 소유한 유효한 Session이 있을 때만 `true`입니다.

### 호환성 Facade로 유지할 공개 API

다음 API는 DSL 자체는 아니지만 이미 공개되어 있습니다. 새 코어 타입을 그대로 노출하지 않고 호환성 Facade로 유지합니다.

| 공개 API | 새 코어에서의 역할 |
| --- | --- |
| `PulseSchedule` | Compiled Plan의 단일 Target 표현을 읽기 전용 값으로 변환합니다. |
| `TimelineSchedule` | Compiled Plan을 기존 절대 시간표 형태로 변환합니다. |
| `PulsePlayer` | 새 Session Factory와 Target Binding을 호출하는 Facade가 됩니다. |
| `MotionValues` | Renderer가 Target 상태를 표현하는 플랫폼 독립 값으로 유지합니다. |
| `swiftUIAnimation` | Easing과 Duration을 SwiftUI Animation으로 변환하는 Adapter로 유지합니다. |

공개 타입을 즉시 삭제하거나 이름을 바꾸지 않습니다. 구현을 새 코어로 위임해 Source Compatibility를 유지합니다.

## 현재 런타임 진단

### 현재 데이터 흐름

```text
DSL 생성
  → PulseSchedule / TimelineSchedule 계산
  → Target별 Motion Track 재구성
  → Target 준비 요청 등록
  → 각 Target에서 Playback Task 생성
  → 상대 시간만큼 Task.sleep
  → SwiftUI MotionValues 변경
```

현재 흐름은 작은 Timeline에서 정상적으로 동작합니다. 하지만 각 단계가 재생 시점에 다시 실행되고, Target마다 Task와 표시 준비 작업을 소유합니다.

### 책임이 섞인 위치

| 현재 위치 | 포함된 책임 | 재설계 방향 |
| --- | --- | --- |
| `PulseSchedule.swift` | Motion 검증, Duration 해석, 순차 시간 계산 | Plan Compiler의 Pulse 정규화 단계로 이동합니다. |
| `TimelineSchedule.swift` | 관계 해석, 정렬, 충돌 검사 | Plan Compiler와 Conflict Validator로 나눕니다. |
| `Timeline+SwiftUI.swift` | Plan 생성, Binding 검증, Target 그룹화, Session 시작 | Binding Resolver와 Session Factory로 나눕니다. |
| `MotionPlaybackSession.swift` | 준비 장벽, Session 소유권, Task 생성, 시간 대기, 렌더링 호출 | Readiness Gate, Session Registry, Scheduler, Renderer로 나눕니다. |
| `PulseTarget.swift` | 공개 핸들, 상태 저장, Player 소유, 준비 Callback, Session 참조 | 공개 핸들과 Target Store를 분리합니다. |
| `View+PulseTarget.swift` | View 연결, 초기 가림, 표시 준비, 재생 허용 | SwiftUI Adapter와 Presentation Gate로 나눕니다. |
| `PulseInitialPresentationBarrier.swift` | ViewController 탐색, 전환 완료 대기, DisplayLink 대기 | 공유 Presentation Gate와 Frame Boundary Provider로 교체합니다. |

### 확인된 확장성 문제

#### Timeline 충돌 검사가 O(n²)입니다

현재 구현은 모든 Motion 쌍을 비교합니다. Motion이 `n`개라면 최대 `n × (n - 1) ÷ 2`번 비교합니다.

새 구현은 시작 시각으로 정렬된 Motion을 한 번 순회합니다. Target별 마지막 활성 구간만 저장해 충돌 검사를 O(n)으로 제한합니다. 정렬까지 포함한 전체 Compile 시간은 O(n log n)을 목표로 합니다.

#### Target 준비 확인이 반복적인 Set 비교를 사용합니다

현재 구현은 Target 하나가 준비될 때마다 준비된 전체 Set과 필요한 전체 Set을 비교합니다.

새 구현은 Session이 남은 Target 수를 관리합니다. Target은 같은 Session에 한 번만 준비 완료를 전달하고, 남은 수가 0이 되는 순간 Session을 시작합니다. Target 준비 처리는 전체 O(t)를 목표로 합니다.

#### Target마다 표시 준비 작업을 만듭니다

현재 `.hidden` Target은 각각 `.task`를 만들고, 활성 ViewController 탐색과 화면 전환 완료 대기를 반복합니다.

새 구현은 한 표시 주기에 하나의 Presentation Gate만 사용합니다. 같은 화면 갱신을 기다리는 Target은 하나의 비동기 작업을 공유합니다.

#### 상대 시간 대기는 오차를 누적할 수 있습니다

현재 Scheduler는 이전 대기가 끝난 시점에서 다음 시간을 다시 기다립니다. Task가 늦게 깨어나면 그 오차가 이후 Motion에 더해질 수 있습니다.

새 Scheduler는 Session 시작 Instant와 각 Event의 절대 Offset을 더한 Deadline까지 기다립니다. 한 Event가 늦어져도 다음 Deadline은 원래 시간표를 유지합니다.

#### Replay마다 같은 시간표를 다시 조립합니다

현재 `play()`는 Schedule 계산, Target별 그룹화, Track 변환을 다시 수행합니다.

새 Compiler는 하나의 `CompiledPlaybackPlan`을 만듭니다. 첫 구현에서는 정확성과 단순성을 위해 `play()`마다 컴파일하되, Compiler를 순수 함수로 분리해 Benchmark 결과에 따라 Plan Cache를 추가할 수 있게 합니다. Target 생명주기와 Binding은 매 재생마다 새로 확인합니다.

## 재설계 원칙

### DSL은 설명만 담당합니다

DSL 값은 Task, Clock, Renderer, View, Session을 직접 소유하지 않습니다. `Pulse`가 SwiftUI Target과 연결되더라도 공개 값의 의미와 Hashable 계약에는 플랫폼 실행 객체가 포함되지 않습니다.

### Compiler는 순수하고 결정론적이어야 합니다

같은 DSL 입력은 같은 `CompiledPlaybackPlan`을 만듭니다. Compiler는 실제 시간, MainActor, SwiftUI, Target 준비 상태에 접근하지 않습니다.

### Runtime은 절대 시각을 사용합니다

모든 Event는 Session의 공통 Origin을 기준으로 실행합니다. 이전 Event가 실제로 끝난 시각을 다음 Event의 기준으로 사용하지 않습니다.

### Session은 재생 소유권의 단위입니다

Task와 취소 상태를 Target에 흩어 놓지 않습니다. 하나의 Pulse 또는 Timeline 재생은 하나의 Session이 소유합니다.

### MainActor는 UI 경계에서만 사용합니다

SwiftUI Target Binding과 MotionValues 변경은 MainActor에서 실행합니다. DSL 검증과 Plan Compile은 MainActor에 의존하지 않습니다.

### 최초 표시 정책은 재생 시간표와 분리합니다

NavigationStack 전환 완료 여부는 Timeline 시간 계산과 관계가 없습니다. Presentation Gate는 View가 초기 상태로 표시될 준비만 보장하고, Scheduler는 준비가 끝난 이후의 절대 시간만 관리합니다.

### 오래된 작업은 값을 쓸 수 없습니다

모든 상태 쓰기는 Session Generation과 Target Lease를 확인합니다. 취소되거나 새 Replay에 대체된 Session은 Task가 늦게 깨어나도 Target을 변경하지 않습니다.

## 목표 아키텍처

```text
Public DSL
  Easing / Motion / Pulse / Timeline
                  │
                  ▼
            Plan Compiler
  Validation / Resolution / Conflict Check
                  │
                  ▼
        CompiledPlaybackPlan
  StartBatch / TargetTrack / TotalDuration
                  │
         ┌────────┴────────┐
         ▼                 ▼
   Binding Resolver   Presentation Gate
   TargetID → Store   Mount → Frame Boundary
         └────────┬────────┘
                  ▼
           Playback Session
     Lease / Generation / State Machine
                  │
                  ▼
              Scheduler
       Clock / Absolute Deadline / Task
                  │
                  ▼
              Renderer
       MotionValues / SwiftUI Transaction
                  │
                  ▼
             Target Store
                  │
                  ▼
              SwiftUI View
```

### 계층별 책임

| 계층 | 입력 | 출력 | 하지 않는 일 |
| --- | --- | --- | --- |
| Public DSL | 사용자 선언 | 설명 값 | 시간 대기, View 변경 |
| Plan Compiler | Pulse 또는 Timeline | Compiled Plan | Target 조회, Task 생성 |
| Binding Resolver | DSL Binding 정보 | Target Binding 집합 | 시간표 계산 |
| Presentation Gate | Target Mount 상태 | 준비 완료 신호 | Motion 순서 계산 |
| Session Registry | Plan과 Binding | Target Lease와 Session | SwiftUI Animation 생성 |
| Scheduler | Plan과 Clock | 실행할 StartBatch | Target 상태 보관 |
| Renderer | StartBatch와 Binding | MotionValues 변경 | Timeline 관계 해석 |
| Target Store | Renderer 명령 | 관찰 가능한 현재 값 | 자체 Scheduler 소유 |

### 동시성 격리

새 코어는 타입마다 격리 위치를 명시합니다.

| 타입 | 격리 | 이유 |
| --- | --- | --- |
| Plan Compiler | 특정 Actor에 격리하지 않음 | 값만 읽고 불변 Plan을 반환하는 순수 계산입니다. |
| Binding Resolver | MainActor | SwiftUI Target Store의 생명주기를 확인합니다. |
| Session Registry | MainActor | Target Lease 교체와 취소 순서를 직렬화합니다. |
| Presentation Gate | MainActor | View Mount와 Frame 준비 상태를 관리합니다. |
| Playback Scheduler | MainActor에서 생성한 단일 Task | Clock 대기 중에는 MainActor를 점유하지 않고, 깨어난 뒤 상태를 순서대로 확인합니다. |
| SwiftUI Renderer | MainActor | Observation 값과 SwiftUI Transaction을 변경합니다. |
| Target Store | MainActor | View가 관찰하는 값을 보관합니다. |

`Task.sleep`과 Clock 대기는 MainActor Thread를 막지 않습니다. 단일 Scheduler를 Background Actor로 옮기면 Actor Hop과 취소 동기화가 늘어나므로 첫 구현에서는 MainActor Task를 유지합니다.

모든 `await` 뒤에는 Session 상태와 Target Lease를 다시 확인합니다. MainActor Task도 대기 중에는 다른 작업이 실행될 수 있으므로, 대기 전에 유효했던 Session이 깨어난 뒤에도 유효하다고 가정하지 않습니다.

## 새 코어 자료구조

아래 타입 이름은 내부 구현을 설명하기 위한 작업명입니다. 공개 API로 노출하지 않습니다.

### `CompiledMotion`

하나의 Motion을 절대 Offset으로 해석한 값입니다.

```swift
struct CompiledMotion {
    let targetID: TargetID
    let declarationIndex: Int
    let motionIndex: Int
    let startOffset: Duration
    let duration: Duration
    let endOffset: Duration
    let motion: Motion
}
```

필수 불변 조건은 다음과 같습니다.

- `startOffset >= .zero`
- `duration > .zero`
- `endOffset == startOffset + duration`
- 같은 Target의 Property 종류는 하나의 Motion 안에서 중복되지 않음
- 모든 Property의 시작값과 끝값이 유한함

### `CompiledTargetTrack`

하나의 Target에서 실행할 Motion을 시간순으로 보관합니다.

```swift
struct CompiledTargetTrack {
    let targetID: TargetID
    let motions: [CompiledMotion]
    let firstMotion: CompiledMotion
    let endOffset: Duration
}
```

Track 안의 Motion은 `startOffset`, `declarationIndex` 순서로 안정적으로 정렬합니다. 같은 Track의 Motion 시간 구간은 겹치지 않습니다.

### `PlaybackStartBatch`

같은 Offset에서 시작할 Motion을 한 MainActor 실행 구간으로 묶습니다.

```swift
struct PlaybackStartBatch {
    let offset: Duration
    let motions: [CompiledMotion]
}
```

같은 `offset`의 Motion은 `declarationIndex` 순서를 유지합니다. Renderer는 Batch 전체를 같은 Scheduler Wake-up에서 적용합니다.

### `CompiledPlaybackPlan`

Scheduler가 바로 실행할 수 있는 불변 값입니다.

```swift
struct CompiledPlaybackPlan {
    let tracks: [TargetID: CompiledTargetTrack]
    let startBatches: [PlaybackStartBatch]
    let targetIDs: Set<TargetID>
    let totalDuration: Duration
}
```

Plan은 Target 객체를 보관하지 않습니다. 같은 Plan을 새로운 Binding과 연결해 다시 실행할 수 있습니다.

### `PlaybackSessionID`와 `TargetLease`

Session은 고유 ID와 Generation을 가집니다.

```text
PlaybackSessionID
  └── generation

TargetLease
  ├── targetID
  ├── sessionID
  └── generation
```

Renderer는 값을 쓰기 전에 Target이 같은 Lease를 유지하는지 확인합니다. 새 Replay가 Target Lease를 가져가면 이전 Session의 쓰기는 무시합니다.

## Plan Compiler 설계

Compiler는 `Pulse`와 `Timeline`을 같은 중간 표현으로 변환합니다.

### 1단계: DSL Snapshot 만들기

재생 요청이 들어오면 DSL의 값과 Binding 참조를 분리합니다.

```text
Pulse / Timeline
  ├── Definition Snapshot: Motion, 관계, TargetID
  └── Binding Snapshot: TargetID, weak Target Store reference
```

Definition Snapshot은 순수 Compiler로 전달합니다. Binding Snapshot은 MainActor의 Binding Resolver가 검사합니다.

### 2단계: Motion 검증과 Duration 정규화

각 Motion을 선언 순서대로 검사합니다.

1. Property 배열이 비어 있지 않은지 확인합니다.
2. 같은 Property Kind가 중복되지 않았는지 확인합니다.
3. 모든 시작값과 끝값이 유한한지 확인합니다.
4. `delay`가 0 이상이며 유한한지 확인합니다.
5. Bezier의 `duration`이 존재하고 0보다 큰지 확인합니다.
6. Spring의 명시적 Duration 또는 Token 기본 Duration을 선택합니다.
7. 정규화한 Duration을 `Duration` 타입으로 변환합니다.

검증 오류는 기존 `PulseScheduleError`와 `TimelineScheduleError` Facade로 변환합니다.

### 3단계: 관계 트리 해석

Compiler는 Timeline Tree를 깊이 우선으로 한 번 순회합니다.

#### Serial

```text
cursor = groupStart

for child in children:
    childResult = compile(child, start: cursor)
    cursor += childResult.duration

groupDuration = cursor - groupStart
```

#### Parallel

```text
for child in children:
    childResult = compile(child, start: groupStart)

groupDuration = max(childResult.duration)
```

#### Stagger

```text
for (index, child) in children:
    childStart = groupStart + interval × index
    childResult = compile(child, start: childStart)

groupDuration = max(interval × index + childResult.duration)
```

각 Motion에 단조 증가하는 `declarationIndex`를 부여합니다. 동일한 Offset에서 선언 순서를 안정적으로 복원하는 기준입니다.

### 4단계: 안정 정렬

모든 `CompiledMotion`을 다음 기준으로 정렬합니다.

1. `startOffset` 오름차순
2. `declarationIndex` 오름차순

목표 시간복잡도는 O(n log n)입니다.

### 5단계: Target 충돌 검사

정렬한 Motion을 한 번 순회하며 Target별 마지막 구간을 저장합니다.

```text
lastMotionByTarget[targetID] = latest non-conflicting motion

if current.startOffset < previous.endOffset:
    conflict
else:
    replace previous with current
```

정렬 이후 검사는 O(n), 추가 메모리는 O(t)입니다.

오류에는 충돌한 두 Motion의 `declarationIndex`와 `TargetID`를 보존합니다. 기존 테스트가 확인하는 오류 의미를 유지합니다.

### 6단계: Track과 StartBatch 만들기

한 번의 순회로 두 인덱스를 함께 만듭니다.

- `TargetID` 기준으로 `CompiledTargetTrack`을 구성합니다.
- 같은 `startOffset` 기준으로 `PlaybackStartBatch`를 구성합니다.
- 마지막 `endOffset`을 `totalDuration`으로 저장합니다.

전체 Compile 목표는 다음과 같습니다.

| 작업 | 목표 시간복잡도 | 목표 공간복잡도 |
| --- | ---: | ---: |
| DSL 순회 | O(g + n) | O(n) |
| Motion 정렬 | O(n log n) | O(n) |
| 충돌 검사 | O(n) | O(t) |
| Track 구성 | O(n) | O(n + t) |
| Batch 구성 | O(n) | O(n) |

`g`는 Timeline Group 수, `n`은 Motion 수, `t`는 Target 수입니다.

## Binding Resolver 설계

Compiler는 Target 객체를 알지 않습니다. Binding Resolver가 MainActor에서 `TargetID`와 실제 Store를 연결합니다.

### Binding 검증 순서

1. Plan이 요구하는 모든 `TargetID`가 Binding Snapshot에 있는지 확인합니다.
2. weak reference가 아직 살아 있는지 확인합니다.
3. 같은 `TargetID`가 서로 다른 Store를 가리키지 않는지 확인합니다.
4. Plan에 없는 Binding은 무시합니다.
5. 검증을 통과하면 불변 `ResolvedBindings`를 만듭니다.

### 실패 정책

| 실패 | `PulsePlayer.play` | `Pulse.play` / `Timeline.play` |
| --- | --- | --- |
| Target ID 불일치 | 기존 오류를 throw | Debug assertion 후 시작하지 않음 |
| Binding 누락 | 내부 오류를 기존 의미로 변환 | Debug assertion 후 시작하지 않음 |
| Target 해제 | 실행하지 않고 반환 | 실행하지 않고 반환 |
| 동일 ID의 서로 다른 Store | Ambiguous Binding 오류 | Debug assertion 후 시작하지 않음 |

Target 검증이 하나라도 실패하면 일부 Track만 실행하지 않습니다. Session 전체를 시작하지 않습니다.

## Presentation Gate 설계

### 해결할 문제

`.hidden` Target은 첫 화면에 완성 상태로 보였다가 사라지면 안 됩니다. 동시에 표시 준비 때문에 Navigation 전환 전체를 기다려서도 안 됩니다.

### 기본 정책

1. `PulseTargetStorage`는 생성 시점부터 `.hidden`의 초기 `MotionValues(opacity: 0)`을 가집니다.
2. `.pulseTarget(_:)`은 View의 첫 `body` 계산부터 이 값을 적용합니다.
3. Binding 검증을 마친 Session은 첫 Motion의 모든 시작값을 Animation 없이 Target에 미리 적용합니다.
4. View Adapter가 Mount를 알리면 Presentation Gate에 Target을 등록합니다.
5. 같은 표시 주기에 등록된 Target은 하나의 Frame Boundary를 공유합니다.
6. 다음 화면 갱신이 시작되면 해당 Batch의 모든 Target을 Ready로 표시합니다.
7. Scheduler는 Navigation 전환 완료를 기다리지 않고 Ready 직후 시작할 수 있습니다.

이 정책은 Opacity뿐 아니라 Scale과 Translate를 포함한 첫 Motion의 전체 시작 상태를 화면에 먼저 반영합니다. 콘텐츠 Motion은 그다음 Frame부터 Navigation 전환과 자연스럽게 겹쳐 실행할 수 있습니다.

### 제거할 동작

- Target마다 ViewController Tree를 탐색하지 않습니다.
- Target마다 `UIViewControllerTransitionCoordinator` Completion을 등록하지 않습니다.
- Target마다 `CADisplayLink`를 만들지 않습니다.
- `refreshCount`를 Target별 상수로 관리하지 않습니다.

### 새 추상화

```text
PresentationGate
  ├── register(targetID, store)
  ├── unregister(targetID)
  └── awaitReady(targetIDs)

FrameBoundaryProvider
  └── nextFrame() async
```

iOS와 macOS 구현은 하나의 화면 갱신 신호를 제공합니다. 테스트 구현은 수동으로 Frame을 진행합니다.

### Ready Batch 합치기

Presentation Gate는 다음 상태를 가집니다.

```text
pendingTargetIDs
inFlightFrameTask
readyTargetIDs
```

Target을 등록할 때 `pendingTargetIDs`에 추가합니다. 실행 중인 Frame Task가 없다면 하나를 시작합니다. Frame Boundary가 도착하면 그 시점의 Pending Target을 하나의 Batch로 가져와 Ready로 바꾸고 Pending에서 제거합니다.

Frame 처리 중 새 Target이 등록되면 다음 Batch에 포함합니다. Unmount된 Target은 Pending과 Ready에서 제거합니다. 여러 Session이 같은 Target 준비를 기다리더라도 Gate는 Target별 Ready 상태만 한 번 변경하고, 각 Session의 Readiness Gate가 필요한 Target 집합을 별도로 확인합니다.

### Frame 정책

기본값은 공유된 다음 화면 갱신 1회입니다. 다음 이유로 0회를 기본값으로 사용하지 않습니다.

- Navigation 전환이 없는 Root View에서도 초기 숨김 상태를 먼저 표시해야 합니다.
- Sheet, Tab 전환, 조건부 View 삽입에서도 같은 규칙을 적용해야 합니다.
- 테스트가 Frame 진행 전과 후의 상태를 명확하게 구분할 수 있습니다.

Navigation 전환 완료 대기는 제거하므로 추가 비용은 60Hz에서 최대 한 Frame, 120Hz에서 최대 한 Frame입니다. 실제 수치는 Benchmark와 시각 테스트에서 기록합니다.

## Target Store와 소유권 설계

### `PulseTarget`과 Store 분리

`PulseTarget`은 공개 상태 핸들로 유지합니다. 내부 `TargetStore`가 실제 상태와 Lease를 관리합니다.

```text
PulseTarget
  └── TargetStore
      ├── id
      ├── values
      ├── presentationState
      ├── activeLease
      └── mountedAdapters
```

Target Store는 자체 `PulsePlayer`나 Scheduler를 즉시 생성하지 않습니다. Session Factory가 재생 요청이 있을 때 Session을 만듭니다.

### Presentation 상태

```text
unmounted
  → mountedWaitingForFrame
  → ready
  → unmounted
```

`.visible` Target은 Mount 즉시 Ready로 처리할 수 있습니다. `.hidden` Target은 Frame Boundary를 통과해야 Ready가 됩니다.

### Playback Lease

```text
unowned
  → leased(sessionID, generation)
  → released
```

새 Session이 Target Lease를 요청하면 기존 Session의 해당 Target 제어권을 회수합니다. 기존 Session은 다음 Scheduler 또는 Renderer 경계에서 Lease 상실을 확인하고 해당 Target Event를 건너뜁니다.

### Target별 취소

`target.cancel()`은 다음 순서로 동작합니다.

1. 현재 Lease를 확인합니다.
2. Session Registry에 Target 취소를 전달합니다.
3. Target Lease를 해제합니다.
4. 예약된 Event에서 Target을 제외합니다.
5. 현재 `MotionValues`는 유지합니다.
6. Session에 남은 Target이 없다면 Scheduler Task를 취소합니다.

## Playback Session 상태 모델

### 상태

```text
created
  → waitingForBindings
  → primingTargets
  → waitingForPresentation
  → scheduled
  → running
  → finished

created / waiting / scheduled / running
  → cancelled

created / waiting
  → failed
```

### 상태 전이 규칙

- Binding 검증을 통과하기 전에는 Target을 초기화하지 않습니다.
- Binding 검증을 통과하면 첫 Motion의 시작값을 Animation 없이 적용합니다.
- 모든 필요한 `.hidden` Target이 Ready가 된 뒤 공통 Origin을 정합니다.
- `scheduled` 이후 Scheduler Task를 하나만 생성합니다.
- 첫 Batch를 적용하는 순간 `running`이 됩니다.
- `totalDuration` Deadline을 통과하고 유효한 Lease가 남아 있으면 `finished`가 됩니다.
- 취소는 여러 번 호출해도 같은 결과를 내야 합니다.
- `finished`, `cancelled`, `failed`는 종료 상태이며 다시 실행하지 않습니다.

### Replay 정책

같은 DSL을 다시 재생하면 새 Session을 만듭니다.

1. 새 Plan과 Binding을 검증합니다.
2. 새 Session ID와 Generation을 만듭니다.
3. 필요한 Target Lease를 원자적으로 가져옵니다.
4. 기존 Session에 Lease 상실을 알립니다.
5. 새 Session이 첫 Motion의 시작값으로 Target을 Prime합니다.
6. `.hidden` Target이 아직 Ready가 아니라면 공유 Frame Boundary를 기다립니다.
7. 새 Origin을 기준으로 재생합니다.

기존 Session의 Task가 늦게 깨어나도 Lease 검증에서 차단됩니다.

## Scheduler 설계

### Clock 추상화

Scheduler는 실제 시간 API를 직접 호출하지 않습니다.

```text
PlaybackClock
  ├── now
  └── sleep(until deadline)

SystemPlaybackClock
  └── ContinuousClock

TestPlaybackClock
  └── 수동으로 진행하는 가상 시간
```

실제 구현은 단조 증가하는 `ContinuousClock`을 사용합니다. 시스템 시간 변경은 재생 순서에 영향을 주지 않습니다.

### Session당 하나의 Task

현재 Target별 Task 대신 Session 전체를 하나의 Task가 실행합니다.

```text
origin = clock.now

for batch in plan.startBatches:
    deadline = origin + batch.offset
    await clock.sleep(until: deadline)
    validateSession()
    await renderer.render(batch)

await clock.sleep(until: origin + plan.totalDuration)
finishSession()
```

Task 수는 Target이나 Motion 수와 무관하게 Session당 O(1)입니다.

### 같은 시각의 Event 처리

Compiler가 같은 Offset을 `PlaybackStartBatch`로 묶기 때문에 Scheduler는 한 번만 깨어납니다. Renderer는 같은 Batch의 유효한 Target을 한 MainActor 실행 구간에서 처리합니다.

### 늦게 깨어난 Event

Scheduler가 Deadline보다 늦게 깨어나면 기다리지 않고 즉시 Batch를 실행합니다. 다음 Batch는 이전 실행 완료 시각이 아니라 원래 Deadline을 유지합니다.

### Background와 앱 생명주기

첫 구현은 앱이 Background로 이동해도 `ContinuousClock` 기준 Deadline을 유지합니다. Foreground로 돌아왔을 때 이미 지난 Batch는 선언 순서대로 즉시 처리하면 여러 Animation이 겹칠 수 있습니다.

따라서 새 Runtime을 활성화하기 전에 다음 정책을 Characterization Test로 확정합니다.

- 현재 Pulse는 Background 복귀를 별도로 보정하지 않습니다.
- 첫 재설계 범위에서도 자동 Pause나 Seek를 추가하지 않습니다.
- Session이 살아 있고 Deadline이 지났다면 남은 Batch를 시간순으로 처리합니다.
- 실제 앱 요구가 생기면 `pause/resume` 설계와 함께 별도 이슈로 다룹니다.

## SwiftUI Renderer 설계

### Renderer 책임

Renderer는 Compiler와 Scheduler가 정한 Event를 SwiftUI 상태 변경으로 번역합니다.

```text
Renderer.render(batch)
  → Lease 확인
  → 이후 Motion의 Start Values 적용
  → SwiftUI Animation 생성
  → End Values 적용
```

Renderer는 Serial, Parallel, Stagger를 알지 않습니다. Batch Offset도 다시 계산하지 않습니다.

### 첫 Motion 초기화

Binding과 Lease 검증을 마친 Session은 Presentation Gate를 기다리기 전에 모든 Target의 첫 Motion 시작값을 Animation 없이 적용합니다. 여러 Target의 초기화는 하나의 `Transaction(disablesAnimations: true)` 안에서 수행합니다.

이 단계를 `prime`이라고 부릅니다. `.hidden` Target은 Prime된 전체 시작 상태를 Frame Boundary에서 한 번 표시합니다. Scheduler가 공통 Origin을 정한 뒤 첫 Batch의 끝값을 각 Motion의 Animation으로 적용합니다.

이미 Ready인 Target을 Replay할 때도 새 Session은 Target을 Prime합니다. 이전 Session의 Lease를 먼저 회수하므로 오래된 Animation이 Prime 결과를 덮어쓸 수 없습니다.

### 이후 Motion 시작값

같은 Target의 두 번째 Motion부터는 해당 Batch를 실행하기 직전에 시작값을 Animation 없이 적용합니다. 바로 이어서 끝값을 Animation으로 적용합니다.

### 상태 쓰기 횟수

- 첫 Motion: 초기화 1회 + 끝값 1회
- 이후 Motion: 시작값 1회 + 끝값 1회
- Animation 중간 Frame: SwiftUI가 처리하며 Pulse는 값을 쓰지 않음

한 번의 값 변경에서 여러 Property를 `MotionValues`에 함께 적용합니다. Property마다 별도 Observation 갱신을 만들지 않습니다.

### Animation 변환

Easing과 Duration을 SwiftUI `Animation`으로 바꾸는 작업은 Renderer Adapter가 담당합니다. Core Plan은 SwiftUI 타입을 저장하지 않습니다.

## 실패와 취소 정책

### Compile 실패

Compile 오류가 하나라도 발생하면 Session을 만들지 않습니다. Target 상태도 변경하지 않습니다.

### Binding 실패

필요한 Target을 모두 연결하지 못하면 부분 재생하지 않습니다.

### Target 해제

- Session 시작 전 해제: Binding 실패로 재생하지 않습니다.
- Session 실행 중 해제: 해당 Target Event를 건너뜁니다.
- 모든 Target 해제: Scheduler Task를 취소하고 Session을 종료합니다.

### Task 취소

Scheduler Task가 취소되면 다음 순서로 정리합니다.

1. 더 이상 Batch를 Renderer에 전달하지 않습니다.
2. Session이 가진 Lease를 해제합니다.
3. Target의 현재 값을 유지합니다.
4. Registry에서 Session을 제거합니다.

### 오류 보고

공개 DSL의 현재 오류 정책을 유지합니다.

- 명시적으로 `throws`인 API는 구조화된 오류를 전달합니다.
- `play()` 편의 API는 Debug에서 개발 오류를 알리고 재생하지 않습니다.
- Target 생명주기가 끝난 정상적인 상황은 오류로 노출하지 않습니다.

## 성능 목표

절대 실행 시간은 기기와 OS에 따라 달라지므로 먼저 Baseline을 기록합니다. 구현 완료 기준은 알고리즘 복잡도와 Baseline 대비 회귀율로 정합니다.

| 지표 | 현재 위험 | 목표 |
| --- | --- | --- |
| Timeline Compile | 충돌 검사 O(n²) | 정렬 포함 O(n log n) |
| 충돌 검사 | 모든 Motion 쌍 비교 | 정렬 후 O(n) |
| Target 준비 | 반복 Set 비교 | 전체 O(t) |
| Scheduler Task | Target마다 1개 | Session마다 1개 |
| Frame Waiter | 숨겨진 Target마다 생성 가능 | 표시 Batch마다 1개 |
| Target Lookup | 반복 순회 가능 | 평균 O(1) |
| Runtime 메모리 | Track과 변환 배열 중복 | O(n + t) |
| 상태 쓰기 | Motion 경계마다 발생 | Motion 경계당 최대 2회 |
| 시간 오차 | 상대 대기 오차 누적 가능 | 공통 Origin의 절대 Deadline 사용 |

### Benchmark 입력 크기

Compiler Benchmark는 같은 시나리오를 다음 크기로 실행합니다.

- 10 Motion / 3 Target
- 100 Motion / 20 Target
- 1,000 Motion / 100 Target
- 10,000 Motion / 1,000 Target

각 크기에서 Serial, Parallel, Stagger, 깊은 중첩, 동일 Target 연속 Motion을 나눠 측정합니다.

Runtime Benchmark는 다음을 측정합니다.

- Session 생성 시간
- Binding Resolver 시간
- Target 준비 완료까지 생성한 Task 수
- 같은 Offset Batch의 Target 시작 시각 편차
- Replay 100회 뒤 남은 Task와 Session 수
- 취소 뒤 발생한 상태 쓰기 수
- Timeline 화면 첫 진입의 Animation Hitch

절대 허용 시간은 Baseline을 기록한 뒤 구현 이슈에서 정합니다. 새 구현은 입력 크기가 10배 증가할 때 충돌 검사 시간이 100배 증가하지 않아야 합니다.

## 테스트 전략

### 1. 공개 DSL Compile Contract Test

README와 Demo에서 사용하는 코드를 별도 Compile Fixture로 고정합니다.

검증할 문법은 다음과 같습니다.

- `@PulseTarget`과 `@PulseTarget(.hidden)`
- `PulseTarget(id:)`
- `Pulse(target:) { ... }.play()`
- `Timeline { serial { parallel { stagger { ... } } } }.play()`
- `AnimateTransition`을 Motion Builder에서 사용하는 방식
- `PulsePlayer.play(_:on:)`

이 Fixture가 컴파일되지 않으면 DSL 호환성 회귀로 처리합니다.

### 2. Compiler 단위 테스트

- 빈 Motion과 빈 Group 거절
- 중복 Property 거절
- 유효하지 않은 값, Delay, Duration 거절
- Spring 기본 Duration 해석
- Serial 시작 시각
- Parallel 공통 시작 시각
- Stagger 간격
- 관계의 깊은 중첩
- 같은 Target의 겹치는 Motion 거절
- 맞닿은 Motion 허용
- 선언 순서 안정성
- 큰 Timeline의 O(n) 충돌 검사 계측

### 3. Virtual Clock Scheduler 테스트

실제 `Task.sleep`을 사용하지 않고 Test Clock을 수동으로 진행합니다.

- Origin 전에는 Event를 실행하지 않음
- Deadline에 정확한 Batch를 실행
- 같은 Offset의 Event를 한 Batch로 실행
- 늦게 Clock을 진행해도 다음 Deadline이 밀리지 않음
- 마지막 Deadline 전에는 `isPlaying == true`
- 마지막 Deadline 후에는 `isPlaying == false`
- 취소 후 Clock을 진행해도 상태를 쓰지 않음
- Replay 후 이전 Generation이 상태를 쓰지 않음
- Target 하나를 취소해도 다른 Target은 계속 재생
- 모든 Target 취소 시 Session Task 종료

### 4. Presentation Gate 테스트

- `.visible` Target은 Mount 후 즉시 Ready
- `.hidden` Target은 Frame 전까지 Ready가 아님
- 같은 표시 주기의 Target이 Frame Waiter 하나를 공유
- Frame이 진행되면 Batch의 모든 Target이 함께 Ready
- Unmount된 Target은 Ready Batch에서 제거
- Root View, NavigationStack, Sheet, Tab, 조건부 삽입에서 첫 상태가 숨김
- 화면 전환 완료를 기다리지 않고 다음 Frame부터 재생 가능

### 5. SwiftUI 통합 테스트

- 첫 진입에서 완성 상태가 먼저 보이지 않음
- Replay와 첫 진입의 Motion 순서가 같음
- 같은 Batch의 Target이 눈에 띄는 시차 없이 시작
- `translateY`, `opacity`, `scale` 조합이 시작값에서 끝값으로 이동
- Replay 중 이전 Animation이 최종값을 덮어쓰지 않음
- Target 해제 후 Crash와 상태 쓰기가 없음

### 6. 성능과 시각 회귀 테스트

- XCTest 또는 별도 Benchmark Target으로 Compiler 시간을 기록합니다.
- Instruments의 Time Profiler로 Compile과 Binding 비용을 확인합니다.
- Animation Hitches로 첫 진입과 Replay를 측정합니다.
- SwiftUI Instrument로 Body Update 횟수를 확인합니다.
- Allocations로 Replay 뒤 Session, Task, Closure가 남지 않는지 확인합니다.
- Demo의 Timeline Preview와 Success Timeline을 Serial, Parallel + Delay 모두 녹화해 비교합니다.

## 구현 파일 구조

초기 구현은 공개 파일 이동을 최소화하고 새 내부 디렉터리를 추가합니다.

```text
Sources/Pulse/
├── Easing/
├── Motion/
├── Preset/
├── Pulse.swift
├── Timeline.swift
├── Compiler/
│   ├── CompiledPlaybackPlan.swift
│   ├── PlaybackPlanCompiler.swift
│   ├── MotionValidator.swift
│   └── TimelineConflictValidator.swift
├── Runtime/
│   ├── PlaybackClock.swift
│   ├── PlaybackSession.swift
│   ├── PlaybackSessionRegistry.swift
│   ├── PlaybackScheduler.swift
│   ├── TargetBindingResolver.swift
│   └── TargetLease.swift
└── SwiftUI/
    ├── SwiftUITargetStore.swift
    ├── SwiftUIRenderer.swift
    ├── SwiftUIPresentationGate.swift
    ├── SwiftUIFrameBoundaryProvider.swift
    ├── PulseTarget.swift
    └── View+PulseTarget.swift
```

기존 `PulseSchedule`과 `TimelineSchedule` 파일은 새 Compiler 결과를 공개 호환 타입으로 변환하는 Facade로 축소합니다.

## 단계별 구현 계획

### 0단계: Baseline과 계약 고정

목적은 기존 코드를 제거하기 전에 잃으면 안 되는 동작을 기록하는 것입니다.

작업:

1. 공개 DSL Compile Fixture를 추가합니다.
2. 기존 45개 테스트가 설명하는 동작을 계약 목록으로 연결합니다.
3. Serial, Parallel, Stagger Schedule을 Golden Data로 저장합니다.
4. Timeline Preview와 Success Timeline 첫 진입 영상을 Baseline으로 기록합니다.
5. Compiler와 Replay의 성능 Baseline을 기록합니다.
6. Runtime V2를 선택할 내부 Feature Switch를 추가합니다.

완료 기준:

- DSL 호환성을 자동으로 검사할 수 있습니다.
- Legacy Runtime의 Schedule과 사용자에게 보이는 동작을 비교할 기준이 있습니다.
- 새 Runtime을 활성화하지 않은 상태에서 기존 테스트와 Demo가 그대로 동작합니다.

### 1단계: 순수 Plan Compiler 구현

목적은 플랫폼과 재생기를 참조하지 않는 시간표 Compiler를 완성하는 것입니다.

작업:

1. `CompiledMotion`, `CompiledTargetTrack`, `PlaybackStartBatch`, `CompiledPlaybackPlan`을 추가합니다.
2. Motion Validator와 Duration Resolver를 구현합니다.
3. Serial, Parallel, Stagger Tree Resolver를 구현합니다.
4. 안정 정렬과 O(n) Conflict Validator를 구현합니다.
5. Track과 StartBatch Index를 한 번의 순회로 만듭니다.
6. 기존 `PulseSchedule`과 `TimelineSchedule`을 새 Plan에서 변환합니다.
7. Legacy와 V2 Schedule을 같은 입력으로 비교합니다.

완료 기준:

- 실제 시간과 SwiftUI 없이 모든 Compile 테스트가 통과합니다.
- 기존 Schedule 테스트가 새 Compiler 결과로 통과합니다.
- 충돌 검사는 정렬 이후 한 번의 순회만 사용합니다.

### 2단계: Clock과 단일 Scheduler 구현

목적은 상대 시간 대기와 Target별 Task를 제거하는 것입니다.

작업:

1. `PlaybackClock`과 수동 `TestPlaybackClock`을 만듭니다.
2. Session 상태 모델을 구현합니다.
3. StartBatch를 절대 Deadline으로 실행하는 Scheduler를 구현합니다.
4. Session당 하나의 Task만 생성합니다.
5. 취소와 종료 시 Task와 Session을 정리합니다.
6. Generation 검증으로 오래된 Wake-up을 차단합니다.

완료 기준:

- Scheduler 테스트가 실제 시간을 기다리지 않고 통과합니다.
- Motion 수와 Target 수를 늘려도 Session당 Task 수는 1개입니다.
- 긴 Timeline에서 이전 Event 지연이 다음 Deadline을 변경하지 않습니다.

### 3단계: Target Binding과 Lease 구현

목적은 Target 생명주기와 재생 소유권을 Session에서 일관되게 관리하는 것입니다.

작업:

1. Binding Snapshot과 Resolver를 구현합니다.
2. Target Store에서 eager `PulsePlayer` 소유를 제거합니다.
3. Session Registry와 Target Lease를 구현합니다.
4. Replay가 기존 Lease를 회수하도록 합니다.
5. Target별 취소와 전체 Session 취소를 분리합니다.
6. weak Target 해제 경로를 테스트합니다.

완료 기준:

- 같은 ID의 서로 다른 Target을 거절합니다.
- Replay 후 이전 Session이 값을 쓰지 못합니다.
- Target 하나를 취소해도 나머지 Timeline은 유지됩니다.
- Target과 Session이 해제된 뒤 순환 참조가 남지 않습니다.

### 4단계: Presentation Gate 구현

목적은 첫 표시 깜빡임을 막으면서 Target별 화면 전환 대기를 제거하는 것입니다.

작업:

1. Target Store의 Presentation 상태를 구현합니다.
2. Session이 첫 Motion 시작값으로 Target을 Prime하는 경로를 연결합니다.
3. SwiftUI Adapter가 Mount와 Unmount를 전달합니다.
4. 같은 표시 주기의 Target을 하나의 Ready Batch로 묶습니다.
5. iOS와 macOS Frame Boundary Provider를 구현합니다.
6. Navigation 전환 탐색과 Target별 DisplayLink를 제거합니다.
7. Root, NavigationStack, Sheet, Tab 경로를 테스트합니다.

완료 기준:

- `.hidden` Target은 첫 표시부터 보이지 않습니다.
- 첫 Motion의 Opacity, Scale, Translate 시작값이 Frame 전에 적용됩니다.
- 한 화면의 여러 Target은 Frame Waiter 하나를 공유합니다.
- Navigation 전환 완료를 기다리지 않아도 첫 Motion이 중간부터 보이지 않습니다.
- 첫 진입과 Replay가 같은 Motion 순서를 보입니다.

### 5단계: SwiftUI Renderer 연결

목적은 새 Scheduler Event를 기존 SwiftUI DSL에 연결하는 것입니다.

작업:

1. `SwiftUIRenderer`를 구현합니다.
2. Batch 초기화와 Motion별 Transaction을 구현합니다.
3. `Pulse.play()`, `Timeline.play()`, `PulsePlayer` Facade를 새 Session Factory에 연결합니다.
4. Runtime V2 Feature Switch로 Demo를 전환합니다.
5. Legacy와 V2의 최종 MotionValues를 비교합니다.
6. Serial과 Parallel Demo의 시각 결과를 비교합니다.

완료 기준:

- 기존 DSL 코드를 바꾸지 않고 Runtime V2로 재생됩니다.
- 기존 단위 테스트와 SwiftUI 통합 테스트가 통과합니다.
- Demo의 첫 진입, Replay, Cancel이 모두 정상입니다.

### 6단계: 성능 검증과 튜닝

목적은 구조적 개선이 실제 실행 비용을 줄였는지 확인하는 것입니다.

작업:

1. Compiler Benchmark를 10개부터 10,000개 Motion까지 실행합니다.
2. Target 준비와 Session 시작 비용을 측정합니다.
3. Replay Stress Test를 실행합니다.
4. Instruments로 Hitch, Allocation, SwiftUI Update를 확인합니다.
5. 결과가 기준을 넘을 때만 Plan Cache나 Compile Offloading을 검토합니다.

완료 기준:

- 충돌 검사 시간이 입력의 제곱으로 증가하지 않습니다.
- Session당 Task 1개 정책이 계측으로 확인됩니다.
- Replay 뒤 종료되지 않은 Session과 Task가 남지 않습니다.
- 첫 진입에 새 Animation Hitch가 생기지 않습니다.

### 7단계: Legacy Runtime 제거

목적은 V2가 모든 계약을 통과한 뒤 중복 구현을 제거하는 것입니다.

삭제 또는 축소 대상:

- 기존 `MotionPlaybackSession`
- 기존 `PlaybackReadinessBarrier`
- Target별 상대 시간 Task 로직
- Target Store의 eager `PulsePlayer`
- Target별 `readyForPlaybackAction`
- ViewController Tree 기반 전환 대기
- Target별 `DisplayRefreshWaiter`
- Timeline 재생 시 중복 Track 조립 로직
- O(n²) Conflict Validator

유지 대상:

- 공개 DSL 타입과 Initializer
- 공개 Schedule과 Error 타입의 의미
- SwiftUI Adapter의 공개 이름
- README와 Demo의 사용 코드

완료 기준:

- Runtime Feature Switch 없이 새 코어만 사용합니다.
- Legacy 파일과 분기가 제거됩니다.
- 전체 테스트, Benchmark, Demo 검증이 통과합니다.

### 8단계: 문서와 개발 체크리스트 갱신

목적은 구현과 문서가 같은 구조를 설명하게 만드는 것입니다.

작업:

1. Core Philosophy의 실행 계층을 새 구조로 갱신합니다.
2. Timeline 최초 진입 Troubleshooting 문서를 Presentation Gate 기준으로 다시 씁니다.
3. Development Checklist에 각 재설계 단계를 연결합니다.
4. README의 내부 설명과 구현 범위를 갱신합니다.
5. 공개 타입의 문서화 주석을 새 책임에 맞춥니다.

완료 기준:

- 문서가 제거된 Legacy 타입을 현재 구조로 설명하지 않습니다.
- 공개 DSL 예제가 실제 코드와 일치합니다.

## 구현 이슈 분할안

코어 교체를 하나의 큰 PR로 만들지 않습니다. 다음 순서로 이슈와 PR을 나눕니다.

1. DSL Compile Contract와 Baseline을 추가합니다.
2. Playback Plan Compiler를 구현합니다.
3. Virtual Clock 기반 Scheduler를 구현합니다.
4. Target Binding과 Session Lease를 구현합니다.
5. Presentation Gate를 구현합니다.
6. SwiftUI Renderer를 새 Runtime에 연결합니다.
7. 성능 Benchmark와 시각 회귀 검증을 추가합니다.
8. Legacy Runtime을 제거합니다.
9. Core 문서와 README를 갱신합니다.

각 PR은 앞 단계의 결과를 사용하지만 독립적으로 테스트하고 되돌릴 수 있어야 합니다.

## 롤백 전략

새 Runtime이 모든 계약을 통과하기 전까지 Legacy Runtime을 삭제하지 않습니다.

### 전환 중 롤백

- 내부 Feature Switch를 Legacy로 돌립니다.
- 새 Compiler는 Schedule 비교 테스트에만 남깁니다.
- Target Store와 공개 DSL은 기존 Runtime 연결을 유지합니다.

### Legacy 제거 후 롤백

Legacy 제거 PR은 새 Runtime 연결 PR과 분리합니다. 문제가 발견되면 Legacy 제거 PR만 되돌려 이전 Runtime을 복구할 수 있어야 합니다.

### 롤백 조건

- 기존 DSL Compile Fixture 실패
- 기존 Schedule 결과 불일치
- 첫 진입에서 완성 상태가 먼저 보이는 회귀
- Replay 후 이전 Session의 상태 쓰기 발생
- Target 해제 시 Crash 또는 Leak 발생
- Compiler 시간복잡도가 목표를 벗어남
- 기존 Demo에서 새로운 Animation Hitch 발생

## 의도적으로 미루는 최적화

다음 최적화는 Benchmark가 필요성을 보여줄 때만 추가합니다.

- DSL 구조 Hash를 사용하는 Plan Cache
- Compiler의 Background Task 실행
- 여러 Session을 합치는 전역 Scheduler
- Frame별 직접 보간
- Animation 객체 Cache
- TargetID 생성 방식 변경

첫 구현에서는 순수 Compiler, Session당 단일 Scheduler, 공유 Presentation Gate만으로 구조를 단순하게 유지합니다.

## 구현 완료 체크리스트

### DSL 호환성

- [ ] README와 Demo의 공개 DSL 코드가 수정 없이 컴파일됩니다.
- [ ] Easing, Motion, Pulse, Timeline 의미가 바뀌지 않습니다.
- [ ] `@PulseTarget`과 `@PulseTarget(.hidden)` 사용법이 유지됩니다.
- [ ] 공개 Schedule과 Error 의미가 유지됩니다.

### Compiler

- [ ] Compile이 SwiftUI와 실제 Clock을 참조하지 않습니다.
- [ ] Serial, Parallel, Stagger 중첩을 결정론적으로 해석합니다.
- [ ] 충돌 검사는 정렬 이후 O(n)입니다.
- [ ] Track과 Batch를 중복 순회 없이 구성합니다.

### Runtime

- [ ] Session당 Scheduler Task는 하나입니다.
- [ ] 모든 Deadline은 공통 Origin을 기준으로 합니다.
- [ ] Replay가 이전 Generation의 상태 쓰기를 막습니다.
- [ ] Target 취소와 Session 취소가 분리됩니다.
- [ ] 종료된 Session과 Task가 Registry에 남지 않습니다.

### Presentation

- [ ] `.hidden` 초기값을 첫 Body부터 적용합니다.
- [ ] 첫 Motion의 전체 시작값을 공유 Frame Boundary 전에 Prime합니다.
- [ ] 같은 표시 주기의 Target이 Frame Waiter를 공유합니다.
- [ ] Navigation 전환 완료를 Target마다 기다리지 않습니다.
- [ ] Root, NavigationStack, Sheet, Tab 진입을 검증합니다.

### SwiftUI

- [ ] Motion 경계에서만 `MotionValues`를 씁니다.
- [ ] 같은 Offset Batch를 한 MainActor 실행 구간에서 시작합니다.
- [ ] 첫 Motion 초기값을 Animation 없이 적용합니다.
- [ ] Animation 중간 Frame은 SwiftUI에 맡깁니다.

### 검증

- [ ] 기존 테스트가 모두 통과합니다.
- [ ] Virtual Clock 테스트가 실제 시간을 기다리지 않습니다.
- [ ] Compiler Benchmark가 목표 복잡도를 확인합니다.
- [ ] Replay Stress Test에서 Leak이 없습니다.
- [ ] 첫 진입과 Replay 영상을 비교합니다.
- [ ] README, Core Philosophy, Troubleshooting이 새 구조와 일치합니다.

## Reviewer 검토 결과

### 확인한 항목

- 공개 DSL 보존 범위와 내부 교체 범위를 분리했습니다.
- 기존 런타임을 바로 삭제하지 않고 계약을 먼저 고정합니다.
- Compiler, Scheduler, Target, Presentation, Renderer 책임을 각각 나눴습니다.
- 시간복잡도, Task 수, 상태 쓰기, 프레임 정책에 검증 가능한 목표를 설정했습니다.
- 실패, 취소, Replay, Target 해제, 롤백 경로를 포함했습니다.
- 구현을 되돌릴 수 있도록 PR을 단계별로 나눴습니다.

### 남은 확인 사항

절대 성능 기준은 Baseline을 측정한 뒤 각 구현 이슈에서 확정합니다. 현재 문서에서는 알고리즘 복잡도와 계측 항목만 계약으로 정합니다.

Background 복귀 정책은 현재 동작을 유지합니다. 자동 Pause와 Resume은 이번 범위에 포함하지 않습니다.

### 판정

`Ready`

이 문서가 리뷰되면 0단계인 DSL Compile Contract와 Baseline 추가부터 시작할 수 있습니다.
