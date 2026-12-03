---
title: WBS-02 Playback Plan Compiler
description: Pulse와 Timeline DSL을 검증하고 Scheduler가 바로 실행할 수 있는 불변 Playback Plan으로 컴파일합니다.
---

# WBS-02 Playback Plan Compiler

## 요약

`PulseSchedule`과 `TimelineSchedule`에 흩어진 검증과 시간 관계 계산을 하나의 순수 Compiler로 통합합니다. Compiler는 SwiftUI, Target 객체, 실제 Clock을 참조하지 않고 같은 입력에서 같은 `CompiledPlaybackPlan`을 반환합니다.

## 구현 결과

- Pulse와 Timeline을 같은 중간 표현으로 컴파일합니다.
- Motion 검증과 Spring Duration 정규화를 한 경로에서 처리합니다.
- Serial, Parallel, Stagger 중첩을 절대 Offset으로 해석합니다.
- Timeline 충돌 검사를 정렬 후 O(n)으로 수행합니다.
- Scheduler용 Start Batch와 Target별 Track을 한 번의 순회로 만듭니다.
- 기존 `PulseSchedule`과 `TimelineSchedule`은 새 Plan을 읽는 호환성 Facade가 됩니다.

## 선행 작업

- [WBS-01 Contract와 Baseline](01-contract-and-baseline.md)

WBS-01의 Compile Fixture와 Golden Data가 준비되기 전에는 기존 의미를 안전하게 비교할 수 없으므로 이 Work Package를 시작하지 않습니다.

## 설계서 참조

- [새 코어 자료구조](../core-runtime-redesign-plan.md#새-코어-자료구조)
- [Plan Compiler 설계](../core-runtime-redesign-plan.md#plan-compiler-설계)
- [성능 목표](../core-runtime-redesign-plan.md#성능-목표)

## 현재 구현과 문제점

현재 `Pulse.makeSchedule()`은 Motion 검증, Duration 선택, 순차 시작 시각 계산을 담당합니다. `Timeline.makeSchedule()`은 관계 트리 해석, 정렬, 충돌 검사를 다시 수행합니다.

`TimelineSchedule.validateConflicts`는 모든 Motion 쌍을 비교합니다. Motion 수를 `n`이라고 하면 비교 횟수는 최대 `n × (n - 1) ÷ 2`입니다. 또한 SwiftUI 재생 단계가 Schedule을 Target별 Track으로 다시 그룹화하므로 같은 정보를 여러 형태로 조립합니다.

## 범위

- Definition Snapshot
- Motion Validator와 Duration Resolver
- Timeline Tree Resolver
- 안정 정렬과 O(n) Conflict Validator
- `CompiledMotion`, `CompiledTargetTrack`, `PlaybackStartBatch`, `CompiledPlaybackPlan`
- 기존 Schedule Facade 변환
- 순수 Compiler 단위 테스트와 복잡도 계측 지점

## 범위 밖

- 실제 Target Store 조회
- Presentation 준비 상태
- Task 생성과 시간 대기
- SwiftUI `Animation` 생성
- Plan Cache와 Background Compile
- 공개 오류 타입 삭제 또는 이름 변경

## 기술 설계

### 입력 분리

재생 요청은 Definition과 Binding을 분리합니다.

```text
Pulse / Timeline
  ├── Definition Snapshot
  │   ├── TargetID
  │   ├── Motion
  │   └── Serial / Parallel / Stagger 관계
  └── Binding Snapshot
      └── TargetID와 weak Target Store 참조
```

Compiler는 Definition Snapshot만 받습니다. Binding Snapshot은 WBS-04의 `TargetBindingResolver`가 MainActor에서 처리합니다. 이 분리로 Compiler가 `PulseTargetStorage`, SwiftUI, Observation에 의존하지 않게 합니다.

### 내부 시간 표현

새 Compiler는 내부 Offset과 Duration에 Swift의 `Duration`을 사용합니다. 공개 `Motion.duration`, `ResolvedMotion`, `ResolvedTimelineMotion`의 `TimeInterval` 계약은 유지합니다.

변환 규칙은 한 곳에 둡니다.

- 입력 `TimeInterval`은 유한성과 부호를 먼저 검사합니다.
- 검증을 통과한 값만 `Duration`으로 바꿉니다.
- 공개 Schedule Facade를 만들 때 `TimeInterval`로 되돌립니다.
- 변환 오차는 WBS-01 Golden Data의 허용 오차 안에 있어야 합니다.

### 핵심 자료구조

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

struct CompiledTargetTrack {
    let targetID: TargetID
    let motions: [CompiledMotion]
    let firstMotion: CompiledMotion
    let endOffset: Duration
}

struct PlaybackStartBatch {
    let offset: Duration
    let motions: [CompiledMotion]
}

struct CompiledPlaybackPlan {
    let tracks: [TargetID: CompiledTargetTrack]
    let startBatches: [PlaybackStartBatch]
    let targetIDs: Set<TargetID>
    let totalDuration: Duration
}
```

이 타입은 모두 내부 불변 값입니다. Target 객체, Task, Clock, Renderer를 보관하지 않습니다.

### 자료구조 불변 조건

`CompiledMotion`은 다음 조건을 만족합니다.

- `startOffset >= .zero`
- `duration > .zero`
- `endOffset == startOffset + duration`
- Property 배열이 비어 있지 않습니다.
- 같은 Motion 안에서 `MotionProperty.Kind`가 중복되지 않습니다.
- Property 시작값과 끝값이 모두 유한합니다.

`CompiledTargetTrack`은 다음 조건을 만족합니다.

- Motion이 하나 이상입니다.
- 모든 Motion의 `targetID`가 Track의 `targetID`와 같습니다.
- `startOffset`, `declarationIndex` 순으로 안정 정렬돼 있습니다.
- Track 안의 Motion 시간 구간이 겹치지 않습니다.
- `endOffset`은 Track에서 가장 늦은 종료 Offset입니다.

`PlaybackStartBatch`는 다음 조건을 만족합니다.

- 같은 Batch의 모든 Motion이 같은 `startOffset`을 가집니다.
- Motion은 `declarationIndex` 순서를 유지합니다.
- 빈 Batch를 만들지 않습니다.

`CompiledPlaybackPlan`은 다음 조건을 만족합니다.

- `tracks.keys`와 `targetIDs`가 같습니다.
- `startBatches`는 Offset 오름차순입니다.
- Plan의 모든 Motion이 Track과 Batch에 각각 정확히 한 번 포함됩니다.
- `totalDuration`은 모든 Motion의 최대 `endOffset`입니다.

### Motion 검증

`MotionValidator`는 선언 순서대로 다음 항목을 검사합니다.

1. Property 배열이 비어 있지 않은지 확인합니다.
2. Property Kind가 한 Motion 안에서 중복되지 않는지 확인합니다.
3. 각 Property의 시작값과 끝값이 유한한지 확인합니다.
4. Delay가 유한하고 0 이상인지 확인합니다.
5. Bezier Duration이 존재하고 유한하며 0보다 큰지 확인합니다.
6. Spring의 명시 Duration 또는 Token 기본 Duration이 유효한지 확인합니다.

첫 오류에서 Compile을 중단합니다. 여러 오류를 한 번에 모으지 않아 기존 오류 순서와 의미를 유지합니다.

### Duration 정규화

`MotionDurationResolver`는 Easing 종류에 따라 하나의 실제 Duration을 반환합니다.

| Easing | 명시 Duration | 결과 |
| --- | --- | --- |
| Bezier | 있음 | 검증한 명시 Duration을 사용합니다. |
| Bezier | 없음 | 기존 공개 오류 범위 안에서 `PulseScheduleError.invalidDuration`으로 실패합니다. 현재 Legacy의 `preconditionFailure`를 구조화된 Compile 실패로 바꿉니다. |
| Spring | 있음 | 검증한 명시 Duration을 사용합니다. |
| Spring | 없음 | Spring Token의 기본 재생 시간을 사용합니다. |

Compiler와 SwiftUI Adapter가 Duration을 따로 선택하지 않습니다. SwiftUI Renderer는 Compiler가 정규화한 Duration만 사용합니다.

### 관계 트리 해석

`PlaybackPlanCompiler`는 Timeline Tree를 깊이 우선으로 한 번 순회합니다. 각 Node Compile 결과는 `motions`와 `duration`을 반환합니다.

Serial은 자식 전체 시간이 끝난 뒤 다음 자식을 시작합니다.

```text
cursor = groupStart
for child in children:
    result = compile(child, start: cursor)
    cursor += result.duration
```

Parallel은 모든 자식을 같은 `groupStart`에서 시작하고 가장 긴 자식 시간을 묶음 시간으로 사용합니다.

Stagger는 `groupStart + interval × declarationOrder`에서 각 자식을 시작하고 가장 늦은 자식 종료를 묶음 시간으로 사용합니다.

빈 Group과 유효하지 않은 Stagger 간격은 기존 `TimelineScheduleError` 의미로 변환할 수 있는 내부 Compile 오류를 반환합니다.

### 선언 순서

Compiler는 Motion을 만날 때마다 단조 증가하는 `declarationIndex`를 부여합니다. Pulse 안의 `motionIndex`는 해당 Pulse의 Motion 순서를 별도로 보존합니다.

`declarationIndex`는 다음 경우에 사용합니다.

- 같은 Offset Motion의 안정적인 정렬
- Start Batch 안의 적용 순서
- 충돌 오류에 포함할 두 선언 위치
- Legacy `ResolvedTimelineMotion.declarationIndex` Facade

### 정렬과 충돌 검사

모든 Motion을 `startOffset`, `declarationIndex` 순으로 한 번 정렬합니다. 정렬 뒤 `TimelineConflictValidator`는 Target별 마지막 Motion을 Dictionary에 저장하며 한 번 순회합니다.

```text
for motion in sortedMotions:
    previous = lastMotionByTarget[motion.targetID]
    if previous exists and motion.startOffset < previous.endOffset:
        throw conflict(previous, motion)
    lastMotionByTarget[motion.targetID] = motion
```

끝 Offset과 다음 시작 Offset이 같으면 충돌하지 않습니다. 같은 Target의 Pulse 외형 구간이 겹치더라도 실제 Motion 구간이 겹치지 않으면 허용합니다.

정렬 후 충돌 검사 목표는 시간 O(n), 추가 공간 O(t)입니다. `t`는 Target 수입니다.

### Track과 Batch 구성

충돌 검사를 통과한 정렬 배열을 한 번 순회하며 다음 두 인덱스를 동시에 만듭니다.

- TargetID별 Motion 배열
- startOffset별 Motion 배열

마지막 요소를 마칠 때 `CompiledTargetTrack`과 `PlaybackStartBatch`를 불변 값으로 확정합니다. Timeline 재생 단계에서 `Dictionary(grouping:)`와 Track 변환을 다시 하지 않습니다.

### 오류 변환

내부 Compiler 오류는 공개 Facade 경계에서 기존 오류로 변환합니다.

| 내부 실패 | Pulse Facade | Timeline Facade |
| --- | --- | --- |
| Motion 검증 실패 | `PulseScheduleError` | `TimelineScheduleError.invalidPulse` |
| 빈 Group | 해당 없음 | `TimelineScheduleError.emptyGroup` |
| Stagger 간격 실패 | 해당 없음 | `TimelineScheduleError.invalidStaggerInterval` |
| 같은 Target 구간 충돌 | 해당 없음 | `TimelineScheduleError.conflictingMotions` |

공개 오류의 associated value와 첫 실패 순서를 WBS-01 Golden Data와 비교합니다.

### Schedule Facade

`Pulse.makeSchedule()`과 `Timeline.makeSchedule()`은 새 Compiler를 호출하고 Plan을 기존 공개 값으로 바꿉니다.

- `PulseSchedule`은 요청한 Target의 Track을 `ResolvedMotion` 배열로 변환합니다.
- `TimelineSchedule`은 모든 Compiled Motion을 `ResolvedTimelineMotion` 배열로 변환합니다.
- 공개 Schedule은 새 내부 타입을 노출하지 않습니다.
- Runtime V2도 같은 Compiler 결과를 사용해 공개 Schedule과 실제 재생 시간표가 달라지지 않게 합니다.

### 복잡도 계약

| 단계 | 시간 | 추가 공간 |
| --- | ---: | ---: |
| DSL Tree 순회 | O(g + n) | O(n) |
| Motion 정렬 | O(n log n) | O(n) |
| 충돌 검사 | O(n) | O(t) |
| Track과 Batch 구성 | O(n) | O(n + t) |

`g`는 Group 수, `n`은 Motion 수, `t`는 Target 수입니다. 정렬을 제외한 단계에서 전체 Motion 배열을 중첩 순회하지 않습니다.

## 예상 파일 변경

### 추가

- `Sources/Pulse/Compiler/PlaybackDefinitionSnapshot.swift`
- `Sources/Pulse/Compiler/CompiledPlaybackPlan.swift`
- `Sources/Pulse/Compiler/PlaybackPlanCompiler.swift`
- `Sources/Pulse/Compiler/MotionValidator.swift`
- `Sources/Pulse/Compiler/MotionDurationResolver.swift`
- `Sources/Pulse/Compiler/TimelineConflictValidator.swift`
- `Tests/PulseTests/PlaybackPlanCompilerTests.swift`
- `Tests/PulseTests/TimelineConflictValidatorTests.swift`

### 수정

- `Sources/Pulse/PulseSchedule.swift`
- `Sources/Pulse/TimelineSchedule.swift`
- `Sources/Pulse/SwiftUI/Timeline+SwiftUI.swift`
- `Sources/Pulse/Motion/Motion.swift`
- 기존 Pulse와 Timeline Schedule 테스트

### 삭제

없습니다. 기존 Schedule 타입과 오류 타입은 Facade로 유지합니다.

## 구현 체크리스트

- [x] Definition Snapshot과 Compile 입력 타입을 정의합니다.
- [x] Compiled Motion, Track, Start Batch, Plan을 구현합니다.
- [x] Motion Validator와 Duration Resolver를 구현합니다.
- [x] Serial, Parallel, Stagger Tree Resolver를 구현합니다.
- [x] 선언 순서와 Motion 순서를 별도로 보존합니다.
- [x] 안정 정렬을 구현합니다.
- [x] Target별 한 번의 순회로 충돌을 검사합니다.
- [x] Track과 Start Batch를 한 번의 순회로 구성합니다.
- [x] `PulseSchedule`과 `TimelineSchedule`을 Facade로 전환합니다.
- [x] 내부 오류를 기존 공개 오류로 변환합니다.

## 검증 체크리스트

- [x] WBS-01 Compile Fixture와 Golden Data가 통과합니다.
- [x] 빈 Motion, 중복 Property, 비유한 값, 잘못된 Delay와 Duration을 거절합니다.
- [x] Spring 기본 Duration과 명시 Duration을 구분합니다.
- [x] Serial, Parallel, Stagger와 깊은 중첩 결과가 일치합니다.
- [x] 같은 Offset에서 선언 순서를 유지합니다.
- [x] 같은 Target의 겹치는 Motion을 거절합니다.
- [x] 맞닿은 Motion과 실제 구간이 겹치지 않는 Pulse를 허용합니다.
- [x] 10,000 Motion 입력에서 충돌 검사 비교 횟수가 Motion 수에 선형으로 증가합니다.
- [x] Compiler 테스트가 MainActor, SwiftUI, 실제 Clock 없이 실행됩니다.

## 구현 결과와 검증 근거

`PlaybackDefinitionSnapshot`은 공개 `Pulse`와 `Timeline`에서 Target 연결과 재생 Closure를 제거하고 선언 값만 복사합니다. `PlaybackPlanCompiler`는 이 Snapshot을 한 번 순회해 절대 Offset을 계산한 뒤 `startOffset`, `declarationIndex` 순으로 정렬합니다. 정렬된 배열은 충돌 검사, Target Track과 Start Batch 구성에 그대로 사용합니다.

`Pulse.makeSchedule()`과 `Timeline.makeSchedule()`은 Compiler 결과를 기존 공개 Schedule 타입으로 변환하는 Facade가 됐습니다. WBS-01의 Compile Fixture와 Golden Data를 포함해 Debug와 Release에서 12개 Suite, 67개 테스트가 통과했습니다. Runtime Feature Switch의 기본값과 SwiftUI 재생 경로는 여전히 Legacy입니다.

충돌 검사 계측 테스트는 같은 Target의 맞닿은 Motion 10,000개에서 다음 값을 확인합니다.

| 항목 | 계측값 |
| --- | ---: |
| 검사한 Motion | 10,000 |
| 직전 Motion 비교 | 9,999 |

같은 Host와 WBS-01 Benchmark 입력을 Release로 5회 실행한 중앙값은 다음과 같습니다.

| 시나리오 | Motion 10개 | Motion 100개 | Motion 1,000개 | Motion 10,000개 |
| --- | ---: | ---: | ---: | ---: |
| 충돌 없음 | 0.008ms | 0.046ms | 0.431ms | 4.788ms |
| 마지막 충돌 | 0.004ms | 0.031ms | 0.272ms | 2.715ms |

WBS-01의 10,000개 기준은 충돌 없음 104.903ms, 마지막 충돌 102.597ms였습니다. 절대 시간은 환경에 따라 달라질 수 있으므로 이 수치는 합격 기준이 아니라 O(n²) 쌍 비교를 제거한 결과를 같은 환경에서 비교하는 근거로 사용합니다.

## 완료 조건

- Pulse와 Timeline이 하나의 Compiler 경로를 사용합니다.
- 같은 Definition Snapshot이 동일한 `CompiledPlaybackPlan`을 만듭니다.
- 기존 Schedule 공개 결과와 오류 의미가 WBS-01 Golden Data와 일치합니다.
- 충돌 검사는 정렬 후 O(n)이며 Track과 Batch를 재생 시점에 다시 조립하지 않습니다.
- Runtime 기본 경로는 여전히 Legacy이며 새 Compiler 결과를 비교할 수 있습니다.

## 롤백

Runtime 재생 경로는 계속 Legacy를 사용합니다. Schedule 회귀가 발견되면 `PulseSchedule`과 `TimelineSchedule`의 Compiler Facade 전환 커밋만 되돌려 이전 Schedule 계산을 복구하고, 새 Compiler와 실패 재현 테스트는 후속 수정에 사용합니다.

## 미결정 사항

- Compiler 결과 Cache는 WBS-07 Benchmark가 반복 Compile 비용을 문제로 확인할 때만 설계합니다.
- Background Compile은 MainActor 지연이 계측된 경우에만 검토합니다.

내부 시간은 `Duration(validatedTimeInterval:)`과 `Duration.timeInterval`로 한 곳에서 변환합니다. 입력값 검증은 변환 전에 `MotionValidator`와 `MotionDurationResolver`가 수행합니다.
