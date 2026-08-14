---
title: Pulse Core Runtime Redesign Plan
description: 공개 DSL을 유지하면서 Pulse Core Runtime의 목표 아키텍처, 책임 경계, 구현 WBS와 완료 기준을 정의합니다.
---

# Pulse Core Runtime Redesign Plan

## 문서의 목적

이 문서는 Pulse의 공개 DSL을 유지하면서 내부 재생 코어를 다시 구현하기 위한 설계 계약입니다.

현재 런타임은 `Pulse`, `Timeline`, `PulseTarget`, SwiftUI 재생을 단계적으로 연결하며 만들어졌습니다. 기능은 동작하지만 Timeline 해석, Target 준비, 화면 전환 대기, 프레임 동기화, Task 예약, SwiftUI 상태 갱신 책임이 서로 가까이 결합되어 있습니다. 새로운 기능을 추가하기 전에 내부 책임과 데이터 흐름을 다시 나눕니다.

이 문서는 목표 아키텍처와 구현 WBS를 함께 관리합니다. 아래 Work Package 순서에 따라 새 코어를 병렬로 만든 뒤, 동작과 성능을 검증하고 기존 런타임을 제거합니다. 각 Work Package의 상세 Tech Spec은 `core-runtime-wbs/` 하위 문서에서 확인합니다.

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

NavigationStack 전환 완료 여부는 Timeline 시간 계산과 관계가 없습니다. 다만 활성 Container Transition은 최초 Motion을 언제 시작할지 결정하는 Presentation 입력입니다. Presentation Gate는 전환 완료를 기다리지 않고 전환 시작 구간에 Scheduler를 연결하며, 활성 전환이 없는 화면에서만 다음 Frame Boundary를 사용합니다.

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
   TargetID → Store   Mount → Start Policy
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
5. 같은 표시 주기에 등록된 Target은 하나의 Presentation Start 결정을 공유합니다.
6. 활성 Container Transition이 있으면 전환과 함께 Batch를 Ready로 표시합니다.
7. 활성 전환이 없으면 다음 Frame Boundary에서 Batch를 Ready로 표시합니다.
8. Scheduler는 Navigation 전환 완료를 기다리지 않고 Ready 직후 시작합니다.

이 정책은 Opacity뿐 아니라 Scale과 Translate를 포함한 첫 Motion의 전체 시작 상태를 먼저 Prime합니다. NavigationStack에서는 콘텐츠 Motion을 화면 전환과 자연스럽게 겹쳐 실행하고, Root와 조건부 삽입에서는 Prime 결과가 한 Frame 반영된 뒤 실행합니다.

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

ContainerTransitionProvider
  └── awaitActiveTransitionStart() async

FrameBoundaryProvider
  └── nextFrame() async
```

iOS Provider는 활성 ViewController 전환이 있으면 `UIViewControllerTransitionCoordinator`의 alongside 구간을 전달합니다. 활성 전환이 없으면 iOS와 macOS Adapter가 하나의 화면 갱신 신호를 제공합니다. 테스트 구현은 전환 결과와 Frame을 독립적으로 제어합니다.

### Ready Batch 합치기

Presentation Gate는 다음 상태를 가집니다.

```text
pendingTargetIDs
inFlightPresentationTask
readyTargetIDs
```

Target을 등록할 때 `pendingTargetIDs`에 추가합니다. 실행 중인 Presentation Task가 없다면 하나를 시작합니다. Task는 활성 전환을 한 번 확인하고, 전환이 없을 때만 Frame Boundary를 기다립니다. 선택한 시작 경계에 도달하면 Snapshot한 Target을 Ready로 바꾸고 Pending에서 제거합니다.

Frame 처리 중 새 Target이 등록되면 다음 Batch에 포함합니다. Unmount된 Target은 Pending과 Ready에서 제거합니다. 여러 Session이 같은 Target 준비를 기다리더라도 Gate는 Target별 Ready 상태만 한 번 변경하고, 각 Session의 Readiness Gate가 필요한 Target 집합을 별도로 확인합니다.

### 시작 경계 정책

시작 경계는 다음 순서로 선택합니다.

1. 활성 Container Transition이 있으면 alongside 시작 구간을 사용합니다.
2. 활성 전환이 있지만 등록이 거절되면 추가 Frame 없이 즉시 시작합니다.
3. 활성 전환이 없으면 공유된 다음 화면 갱신 1회를 기다립니다.
4. 이미 Ready인 Replay는 새 경계를 기다리지 않습니다.

전환이 없는 환경에서 0회를 기본값으로 사용하지 않는 이유는 다음과 같습니다.

- Navigation 전환이 없는 Root View에서도 초기 숨김 상태를 먼저 표시해야 합니다.
- Sheet, Tab 전환, 조건부 View 삽입에서도 같은 규칙을 적용해야 합니다.
- 테스트가 Frame 진행 전과 후의 상태를 명확하게 구분할 수 있습니다.

Navigation 전환에서는 DisplayLink 대기를 추가하지 않습니다. Root와 조건부 삽입에서는 주사율과 관계없이 최대 한 Frame Boundary만 사용합니다. 고정된 지연 시간이나 전환 Duration 추정값은 사용하지 않습니다.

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
  → mountedWaitingForPresentation
  → ready
  → unmounted
```

`.visible` Target은 Mount 즉시 Ready로 처리할 수 있습니다. `.hidden` Target은 선택된 Presentation Start 경계를 통과해야 Ready가 됩니다.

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
6. `.hidden` Target이 아직 Ready가 아니라면 활성 전환 또는 공유 Frame Boundary를 기다립니다.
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

이 단계를 `prime`이라고 부릅니다. 활성 Container Transition이 없으면 `.hidden` Target은 Prime된 전체 시작 상태를 Frame Boundary에서 한 번 표시합니다. 전환 중에는 Prime을 마친 뒤 전환의 alongside 시작 구간에서 Scheduler Origin을 정합니다. Scheduler는 첫 Batch의 끝값을 각 Motion의 Animation으로 적용합니다.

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
- 활성 Container Transition에서는 Frame을 기다리지 않고 함께 Ready
- 전환 시작 등록이 거절돼도 Frame 지연을 추가하지 않음
- Unmount된 Target은 Ready Batch에서 제거
- Root View, NavigationStack, Sheet, Tab, 조건부 삽입에서 첫 상태가 숨김
- Navigation 전환 완료를 기다리지 않고 전환과 함께 재생 가능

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


## 구현 WBS

이 절은 코어 교체의 전체 순서, 의존성, 상태를 관리합니다. 각 Work Package 문서는 이 설계서의 관련 절을 참조하고, 해당 단계의 구현 범위와 검증 방법, 완료 조건을 구체화합니다.

문서 책임은 다음과 같이 나눕니다.

- 이 문서는 목표 아키텍처, 코어 계약, Work Package 순서와 상태를 관리합니다.
- Work Package 문서는 해당 단계의 Tech Spec과 구현·검증 체크리스트를 관리합니다.
- 하위 문서의 세부 설계를 이 문서에 반복해서 적지 않습니다.

### WBS 목록

| WBS | Work Package | 구현 결과 | 선행 작업 | 상태 |
| --- | --- | --- | --- | --- |
| 01 | [Contract와 Baseline](core-runtime-wbs/01-contract-and-baseline.md) | 공개 DSL과 Legacy 동작을 자동 회귀 기준으로 고정 | 없음 | 완료 |
| 02 | [Playback Plan Compiler](core-runtime-wbs/02-playback-plan-compiler.md) | DSL을 결정론적인 불변 실행 계획으로 변환 | 01 | 완료 |
| 03 | [Clock과 Scheduler](core-runtime-wbs/03-clock-and-scheduler.md) | 절대 Deadline을 사용하는 Session당 단일 Scheduler 구현 | 02 | 완료 |
| 04 | [Target Binding과 Lease](core-runtime-wbs/04-target-binding-and-lease.md) | Target 생명주기, Session 소유권, Replay와 Cancel을 일관되게 관리 | 02 | 완료 |
| 05 | [Presentation Gate](core-runtime-wbs/05-presentation-gate.md) | 초기 상태와 첫 Frame을 표시 주기 단위로 동기화 | 04 | 완료 |
| 06 | [SwiftUI Runtime Integration](core-runtime-wbs/06-swiftui-runtime-integration.md) | 새 Compiler와 Runtime을 기존 SwiftUI 공개 API에 연결 | 03, 04, 05 | 완료 |
| 07 | [Performance와 Regression](core-runtime-wbs/07-performance-and-regression.md) | 복잡도, Task, 메모리, 시각 동작의 회귀 여부를 계측 | 06 | 완료 |
| 08 | [Legacy Runtime 제거](core-runtime-wbs/08-legacy-runtime-removal.md) | 중복 재생 경로와 임시 Feature Switch 제거 | 07 | 예정 |
| 09 | [문서와 Release 준비](core-runtime-wbs/09-documentation-and-release.md) | 코드·문서·Demo가 최종 Runtime을 같은 방식으로 설명 | 08 | 예정 |

### 의존 관계

```text
WBS-01 Contract와 Baseline
  └── WBS-02 Playback Plan Compiler
      ├── WBS-03 Clock과 Scheduler ──────────┐
      └── WBS-04 Target Binding과 Lease      │
          └── WBS-05 Presentation Gate       │
                                             ▼
                         WBS-06 SwiftUI Runtime Integration
                                             │
                                             ▼
                         WBS-07 Performance와 Regression
                                             │
                                             ▼
                         WBS-08 Legacy Runtime 제거
                                             │
                                             ▼
                         WBS-09 문서와 Release 준비
```

WBS-03과 WBS-04는 WBS-02가 끝난 뒤 병렬로 구현할 수 있습니다. WBS-05는 Target Store와 Lease 계약을 사용하므로 WBS-04가 먼저 끝나야 합니다. WBS-06은 Clock, Session, Presentation 계약을 모두 사용합니다.

### 상태 정의

상태는 다음 네 가지만 사용합니다.

| 상태 | 기준 |
| --- | --- |
| 예정 | Tech Spec은 준비됐지만 구현을 시작하지 않았습니다. |
| 진행 중 | 구현 또는 검증이 진행 중이며 완료 조건을 아직 모두 통과하지 않았습니다. |
| 완료 | 구현, 자동 테스트, 수동 확인, 문서 영향 점검을 모두 끝냈습니다. |
| 보류 | 외부 결정이나 선행 작업 때문에 시작하거나 완료할 수 없습니다. |

문서 작성 완료를 Work Package 구현 완료로 보지 않습니다. WBS 표의 상태는 코드와 검증 결과를 기준으로 바꿉니다.

### Work Package 관리 규칙

#### 번호를 유지합니다

구현을 시작한 뒤에는 기존 WBS 번호를 다시 매기지 않습니다. 범위가 커지면 `WBS-05.1`, `WBS-05.2`처럼 하위 Work Package로 나누고 WBS 표에 추가합니다.

#### 하나의 결과를 만듭니다

각 Work Package는 독립적으로 검증할 수 있는 결과를 하나만 만듭니다. 하나의 완료 조건이 서로 독립적인 결과를 요구하면 Work Package를 나눕니다.

#### 선행 계약을 먼저 갱신합니다

후속 Work Package에서 앞 단계의 공개 계약이나 불변 조건을 바꿔야 한다면 이 설계서와 선행 Work Package를 먼저 갱신합니다. 구현 편의를 위해 완료된 계약을 암묵적으로 바꾸지 않습니다.

#### 상태와 근거를 함께 갱신합니다

Work Package를 완료하는 PR은 다음 항목을 함께 갱신합니다.

- 이 문서의 WBS 상태
- Work Package 구현·검증 체크리스트
- 완료 조건을 확인한 테스트 또는 계측 근거
- 새롭게 확인하거나 해결한 미결정 사항
- 기준 설계서와 사용자 문서에 미친 영향

#### PR 크기와 WBS 크기를 분리합니다

하나의 Work Package는 여러 개의 작은 PR로 구현할 수 있습니다. 각 PR은 빌드와 테스트가 가능한 상태로 끝나야 합니다. Work Package 상태는 마지막 완료 조건을 통과할 때만 `완료`로 바꿉니다.

### 공통 품질 게이트

모든 Work Package는 다음 조건을 지킵니다.

- `swift test`가 통과합니다.
- 기존 공개 DSL Compile Fixture가 통과합니다.
- Legacy와 새 Runtime을 함께 유지하는 동안 Legacy 기본 동작을 깨지 않습니다.
- 공개 API 변경이 필요하면 별도 승인과 호환성 계획을 먼저 받습니다.
- 새 내부 타입은 맡은 책임과 Actor 격리를 문서화합니다.
- Task, Session, Target Store가 종료 뒤 남지 않는 경로를 테스트합니다.
- 성능 수치는 측정 결과로 정하고 근거 없는 절대 기준을 만들지 않습니다.

### 다음 작업

[WBS-07 Performance와 Regression](core-runtime-wbs/07-performance-and-regression.md)까지 완료했습니다. 구조 계측, Replay·Cancel 수명주기, Release Benchmark와 Demo 시각 회귀가 `Ready` 판정을 받아 패키지 기본 Runtime을 V2로 전환했습니다. 다음은 [WBS-08 Legacy Runtime 제거](core-runtime-wbs/08-legacy-runtime-removal.md)에서 중복 재생 경로와 임시 선택 코드를 제거합니다. WBS-08이 끝날 때까지 `-PulseRuntimeLegacy` 또는 `PULSE_RUNTIME=legacy` 롤백 경로를 유지합니다.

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

## 설계서 관리 원칙

- 공개 DSL이나 코어 불변 조건이 바뀌면 이 문서를 먼저 갱신합니다.
- 구현 순서나 Work Package 상태가 바뀌면 이 문서의 구현 WBS를 갱신합니다.
- 하나의 Work Package 안에서만 필요한 세부 설계와 체크리스트는 해당 하위 문서에 기록합니다.
- 구현 중 새 제약이 확인되면 관련 Work Package에 근거를 기록하고, 여러 Work Package에 영향을 주는 결정만 이 문서에 반영합니다.
- Legacy Runtime을 제거한 뒤에는 현재 런타임 진단을 역사적 배경으로 표시하거나 별도 결정 기록으로 옮깁니다.
