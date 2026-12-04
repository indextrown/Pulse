---
title: WBS-04 Target Binding과 Lease
description: TargetID를 살아 있는 Target Store와 연결하고 Session의 재생 소유권, Replay, Cancel과 해제를 관리합니다.
---

# WBS-04 Target Binding과 Lease

## 요약

DSL에 담긴 `TargetID`와 SwiftUI가 소유한 Target Store를 안전하게 연결합니다. 하나의 Session이 여러 Target의 재생 소유권을 원자적으로 얻고, Replay나 Cancel이 발생하면 이전 Session의 쓰기를 Lease와 Generation으로 차단합니다.

## 구현 결과

- Compiler 입력과 Target 객체 참조를 분리한 Binding Snapshot을 만듭니다.
- 모든 필수 Target이 살아 있고 식별자가 모호하지 않을 때만 Session을 시작합니다.
- Target Store가 `PulsePlayer`와 Session 객체를 직접 소유하지 않습니다.
- Session Registry가 Session 생명주기와 Target Lease를 한 MainActor 경계에서 관리합니다.
- Target별 Cancel과 Session 전체 Cancel을 구분합니다.
- Replay 뒤 이전 Session은 Scheduler가 늦게 깨어나도 Target 값을 쓰지 못합니다.

## 선행 작업

- [WBS-02 Playback Plan Compiler](02-playback-plan-compiler.md)

WBS-03과 병렬로 구현할 수 있습니다. WBS-03은 Scheduler의 시간 계약을 만들고, 이 Work Package는 Session과 Target 소유권 계약을 만듭니다. 두 결과는 WBS-06에서 연결합니다.

## 설계서 참조

- [Binding Resolver 설계](../core-runtime-redesign-plan.md#binding-resolver-설계)
- [Target Store와 소유권 설계](../core-runtime-redesign-plan.md#target-store와-소유권-설계)
- [Playback Session 상태 모델](../core-runtime-redesign-plan.md#playback-session-상태-모델)
- [실패와 취소 정책](../core-runtime-redesign-plan.md#실패와-취소-정책)

## 현재 구현과 문제점

현재 `PulseTargetStorage`는 다음 책임을 함께 가집니다.

- 관찰 가능한 `MotionValues` 저장
- eager `PulsePlayer` 생성
- 활성 Session weak 참조
- 최초 표시 준비 Callback 한 개
- Reset과 Start/End Value 적용
- Cancel과 isPlaying 질의

`MotionPlaybackSession`은 Target별 UUID와 Task Dictionary를 관리합니다. `TimelinePlaybackPlan`은 재생 시점마다 Timeline을 순회하며 Binding을 검증합니다.

이 구조에서는 Target 상태, 표시 준비, Session 소유권, Scheduler가 서로 직접 연결됩니다. 같은 Target을 새 Session이 가져갈 때 어떤 객체가 이전 재생을 취소하고 최종값 쓰기를 차단하는지도 여러 타입에 나뉩니다.

## 범위

- Binding Snapshot과 weak Store 참조
- `TargetBindingResolver`
- `ResolvedBindings`
- `PlaybackSessionID`, Generation, `TargetLease`
- `PlaybackSessionRegistry`
- Target Store의 상태와 Lease
- Session 상태 전이의 Binding·소유권 부분
- Replay, Target Cancel, Session Cancel, Target 해제
- 순환 참조와 종료 정리 테스트

## 범위 밖

- Timeline 시간 계산
- Clock Deadline 실행
- Presentation Frame 대기
- SwiftUI Animation 생성과 상태 적용
- TargetID 생성 방식 변경
- `PulseTarget` 공개 생성 문법 변경

## 기술 설계

### 소유권 그래프

최종 소유권은 다음 방향을 따릅니다.

```text
SwiftUI View State
  └── Target Store
      ├── MotionValues
      ├── Presentation State
      └── TargetLease 값

Runtime Coordinator
  └── PlaybackSessionRegistry
      └── PlaybackSession
          ├── CompiledPlaybackPlan
          ├── weak Target Store References
          └── Scheduler Handle
```

Session이 Target Store를 강하게 소유하지 않습니다. View 생명주기가 끝나면 Store가 해제될 수 있어야 합니다. Target Store도 Session이나 Scheduler를 강하게 소유하지 않고 현재 Lease 값만 보관합니다.

### Public Handle과 Store 분리

`PulseTarget`은 현재 공개 역할을 유지합니다.

- `@PulseTarget`과 직접 생성 방식을 모두 지원합니다.
- SwiftUI `@State`가 Store의 안정적인 생명주기를 관리합니다.
- `id`, `values`, `cancel()`, `isPlaying` 공개 의미를 유지합니다.
- `.visible`과 `.hidden` 초기값 계약을 유지합니다.

내부 `SwiftUITargetStore`는 Observation의 `@Observable`을 사용합니다. `ObservableObject`, `@StateObject`, `@ObservedObject`를 새로 요구하지 않습니다.

Store가 보관할 값은 다음으로 제한합니다.

```text
id
values
presentationState
activeLease
mountedAdapterCount 또는 Mount Token
```

Store 생성 시 `PulsePlayer`를 만들지 않습니다. 재생 요청이 들어왔을 때 Runtime Coordinator가 Session을 만듭니다.

WBS-04에서는 기존 공개 재생 경로가 Legacy Runtime을 계속 사용합니다. 따라서 Store는 Legacy 호환을 위한 활성 Session weak 참조와 표시 준비 Callback을 임시로 유지합니다. eager `PulsePlayer`는 제거하고, Legacy 전용 필드는 WBS-06 연결과 WBS-08 제거 전까지 V2 Lease와 분리해 사용합니다.

### Definition과 Binding Snapshot

`Pulse`와 `Timeline`에서 다음 두 Snapshot을 같은 MainActor Turn에 추출합니다.

- Definition Snapshot: TargetID, Motion, Timeline 관계를 값으로 보관합니다.
- Binding Snapshot: 각 TargetID와 weak Store 참조를 보관합니다.

DSL 값의 `Hashable` 의미에는 Store 객체 식별자를 포함하지 않습니다. Binding Snapshot은 Compile 입력과 분리하고 재생마다 새로 만듭니다.

### Binding Resolver

`TargetBindingResolver`는 MainActor에서 다음 순서로 검사합니다.

1. Plan의 모든 `targetIDs`를 순회합니다.
2. Binding Snapshot에 필요한 TargetID가 있는지 확인합니다.
3. weak Store가 아직 살아 있는지 확인합니다.
4. Store의 실제 ID가 Binding의 TargetID와 같은지 확인합니다.
5. 같은 TargetID가 서로 다른 Store 객체를 가리키는지 확인합니다.
6. Plan에 없는 Binding은 무시합니다.
7. 모두 통과하면 불변 `ResolvedBindings`를 반환합니다.

하나라도 실패하면 부분 Binding을 반환하지 않습니다. Session은 Target 값을 변경하지 않고 시작 전 실패 또는 조용한 종료 정책으로 이동합니다.

### Binding 오류 정책

| 실패 | throwing API | `Pulse.play()`와 `Timeline.play()` |
| --- | --- | --- |
| TargetID 불일치 | 기존 `PulsePlayerError`로 throw | Debug assertion 후 시작하지 않습니다. |
| Binding 누락 | 내부 오류를 기존 의미로 변환 | Debug assertion 후 시작하지 않습니다. |
| Store 해제 | 기존 생명주기 정책에 따라 반환 | 조용히 재생하지 않습니다. |
| 같은 ID의 서로 다른 Store | Ambiguous Binding 오류 | Debug assertion 후 시작하지 않습니다. |

Store 해제는 View가 사라진 정상 생명주기일 수 있으므로 편의 `play()`에서 사용자 오류로 노출하지 않습니다.

### Session 식별자와 Generation

각 재생 요청은 고유한 `PlaybackSessionID`와 Generation을 가집니다.

```text
PlaybackSessionID
  ├── stable unique value
  └── generation
```

Generation은 같은 Target 집합을 새 Session이 가져갈 때 이전 실행과 새 실행을 구분합니다. UUID만 비교해도 고유성은 얻을 수 있지만, 명시적인 Generation은 Replay 순서와 테스트 가독성을 높입니다.

구체적인 저장 형식은 내부 구현으로 두고 다음 계약을 지킵니다.

- 새 재생은 이전 재생과 다른 ID 또는 Generation을 가집니다.
- Lease와 Scheduler가 같은 Session 식별 정보를 사용합니다.
- 종료된 Session 식별자를 재사용하지 않습니다.

### Target Lease

```swift
struct TargetLease {
    let targetID: TargetID
    let sessionID: PlaybackSessionID
    let generation: UInt64
}
```

Target Store는 `activeLease`를 값으로 보관합니다. Renderer는 값을 쓰기 전에 Store의 Lease가 Session이 가진 Lease와 같은지 확인합니다.

Lease는 다음 불변 조건을 가집니다.

- 한 Target Store에는 동시에 하나의 Active Lease만 있습니다.
- 하나의 Session이 같은 Target Lease를 두 번 획득하지 않습니다.
- 새 Session이 Lease를 획득하면 기존 Session은 해당 Target 소유권을 잃습니다.
- Lease를 잃은 Session은 Target 값을 쓸 수 없습니다.
- 종료 정리에서 자기 Session과 일치하는 Lease만 해제합니다.

### 원자적인 Lease 획득

여러 Target을 사용하는 Timeline은 다음 과정을 하나의 MainActor 동기 구간에서 처리합니다.

1. 모든 Binding을 검증합니다.
2. 새 Session과 필요한 Lease 목록을 만듭니다.
3. 기존 Lease 소유 Session을 수집합니다.
4. 모든 Target Store에 새 Lease를 기록합니다.
5. 기존 Session에 Lease 상실을 전달합니다.
6. 새 Session을 Registry에 등록합니다.

이 과정 사이에는 `await`를 두지 않습니다. 일부 Target만 새 Session에 넘어간 채 중단되는 상태를 만들지 않습니다.

### Playback Session Registry

Registry는 MainActor에서 다음 인덱스를 관리합니다.

```text
sessionsByID
Registry 전체 generation source
Target Store의 activeLease
```

Registry 책임은 다음과 같습니다.

- Session 생성과 등록
- Target Lease 획득과 이전 소유자 알림
- Target별 Cancel 전달
- Session 전체 Cancel
- 종료 Session 제거
- Session이 가진 Lease 정리

Registry는 Motion을 컴파일하거나 SwiftUI 값을 변경하지 않습니다.

### Session 상태

이 Work Package는 다음 상태 전이를 구현합니다.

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

created / waiting / scheduled / running
  → failed
```

WBS-04에서는 상태 모델과 허용 전이를 만들고, WBS-03 Scheduler와 WBS-05 Presentation Event는 Port 또는 테스트 Double로 연결합니다.

종료 상태는 다시 실행하지 않습니다. 잘못된 상태 전이 요청은 Debug assertion 또는 내부 오류로 감지하고 Target 값을 변경하지 않습니다.

### Replay

같은 DSL을 다시 재생하면 기존 Session을 재사용하지 않고 새 Session을 만듭니다.

1. 새 Definition을 컴파일하거나 기존 Plan을 받습니다.
2. 새 Binding을 검증합니다.
3. 새 Session ID와 Generation을 발급합니다.
4. 필요한 Target Lease를 한 번에 획득합니다.
5. 기존 Session은 잃은 Target을 실행 대상에서 제거합니다.
6. 새 Session은 첫 Motion 시작값으로 Target을 Prime합니다.
7. 준비가 끝나면 새 Origin으로 Scheduler를 시작합니다.

이전 Session Task를 취소하는 것만으로 안전성을 가정하지 않습니다. Task가 이미 깨어난 경우에도 Renderer Lease 검증이 상태 쓰기를 차단합니다.

### Target별 Cancel

`PulseTarget.cancel()`은 현재 Target의 Lease를 기준으로 Registry에 취소를 전달합니다.

1. Store의 Active Lease를 읽습니다.
2. Registry에서 해당 Session을 찾습니다.
3. Session 실행 대상에서 TargetID를 제거합니다.
4. 자기 Lease와 일치할 때만 Store Lease를 해제합니다.
5. 아직 실행하지 않은 Target Event를 건너뜁니다.
6. 현재 `MotionValues`는 유지합니다.
7. Session에 Target이 남아 있지 않으면 Session 전체를 취소합니다.

다른 Target의 Timeline 재생은 계속됩니다.

### Session 전체 Cancel

Session 전체 Cancel은 다음을 수행합니다.

- 상태를 `cancelled`로 바꿉니다.
- Scheduler Handle을 취소합니다.
- Session이 소유한 모든 Lease를 조건부 해제합니다.
- Completion을 한 번만 전달합니다.
- Registry에서 Session을 제거합니다.
- 현재 Target 값은 유지합니다.

Cancel을 여러 번 호출해도 결과가 달라지지 않아야 합니다.

### Target 해제

Session은 weak Store 참조를 사용합니다.

- Session 시작 전 해제: Binding 실패로 시작하지 않습니다.
- Prime 전 해제: Session 전체를 시작하지 않습니다.
- 실행 중 일부 해제: 해당 Target Event를 건너뛰고 나머지는 계속합니다.
- 실행 중 모든 Target 해제: Scheduler를 취소하고 Session을 종료합니다.

해제된 Store를 오류 메시지 생성이나 정리 과정에서 다시 강하게 잡지 않습니다.

### 순환 참조 방지

- Registry는 실행 중 Session을 강하게 소유할 수 있습니다.
- Session은 Registry에 완료를 알릴 때 weak Port 또는 비소유 Callback을 사용합니다.
- Session은 Target Store를 weak reference로 보관합니다.
- Target Store는 Session 객체 대신 Lease 값만 보관합니다.
- Scheduler Task는 종료 시 Session과 Callback 참조를 해제합니다.

Leak 테스트는 Target, Session, Scheduler Handle 각각에 weak Probe를 두고 종료 뒤 모두 `nil`이 되는지 확인합니다.

## 예상 파일 변경

### 추가

- `Sources/Pulse/Runtime/TargetBindingSnapshot.swift`
- `Sources/Pulse/Runtime/TargetBindingResolver.swift`
- `Sources/Pulse/Runtime/ResolvedBindings.swift`
- `Sources/Pulse/Runtime/PlaybackSessionID.swift`
- `Sources/Pulse/Runtime/TargetLease.swift`
- `Sources/Pulse/Runtime/PlaybackSession.swift`
- `Sources/Pulse/Runtime/PlaybackSessionRegistry.swift`
- `Sources/Pulse/SwiftUI/SwiftUITargetStore.swift`
- `Tests/PulseTests/TargetBindingResolverTests.swift`
- `Tests/PulseTests/PlaybackSessionRegistryTests.swift`

### 수정

- `Sources/Pulse/SwiftUI/PulseTarget.swift`
- `Sources/Pulse/SwiftUI/Pulse+SwiftUI.swift`
- `Sources/Pulse/SwiftUI/PulsePlayer.swift`
- `Sources/Pulse/SwiftUI/View+PulseTarget.swift`

### 삭제

없습니다. Legacy Storage와 Session 필드는 WBS-08에서 제거합니다.

## 구현 체크리스트

- [x] Definition과 Binding Snapshot을 분리합니다.
- [x] weak Store 참조와 `ResolvedBindings`를 구현합니다.
- [x] Binding 누락, 해제, ID 불일치, Ambiguous Store 검증을 구현합니다.
- [x] Public Handle과 Target Store 책임을 분리합니다.
- [x] Target Store에서 eager `PulsePlayer`를 제거합니다.
- [x] Session ID, Generation, Target Lease를 구현합니다.
- [x] Registry와 Session 상태 전이를 구현합니다.
- [x] 여러 Target Lease를 하나의 MainActor 구간에서 획득합니다.
- [x] Replay가 이전 Session의 Lease를 회수하도록 구현합니다.
- [x] Target Cancel과 Session Cancel을 분리합니다.
- [x] Target 해제와 종료 정리를 구현합니다.

## 검증 체크리스트

- [x] 필요한 Binding이 하나라도 없으면 Session을 시작하지 않습니다.
- [x] 해제된 Target에 접근하지 않고 재생 요청을 종료합니다.
- [x] 같은 ID의 서로 다른 Store를 거절합니다.
- [x] 같은 Store를 반복 참조하는 Binding은 하나로 정규화합니다.
- [x] 여러 Target Lease 획득 중 부분 성공 상태가 생기지 않습니다.
- [x] Replay 후 이전 Session이 Target 값을 쓸 권한을 잃습니다.
- [x] Target 하나를 취소해도 다른 Target Lease는 유지됩니다.
- [x] 모든 Target을 취소하면 Session이 종료됩니다.
- [x] 종료된 Session과 Lease가 Registry에 남지 않습니다.
- [x] Target, Session, Scheduler Handle 사이에 순환 참조가 없습니다.
- [x] `@PulseTarget`과 직접 생성 방식의 ID 안정성이 유지됩니다.

## 구현 결과와 검증 근거

- `TargetBindingSnapshot`은 `Pulse`와 `Timeline`에서 TargetID와 weak Store 연결만 추출하며 Compiler의 Definition Snapshot과 분리됩니다.
- `TargetBindingResolver`는 필요한 Binding 전체를 검사한 뒤에만 `ResolvedBindings`를 반환합니다. 누락, Store 해제, ID 불일치, Ambiguous Store를 구조화된 오류로 구분합니다.
- `SwiftUITargetStore`는 V2 재생 소유권을 `TargetLease` 값으로 보관하며 Player나 Scheduler를 생성하거나 강하게 소유하지 않습니다.
- `PlaybackSessionRegistry`는 Registry 전체에서 증가하는 Generation을 발급하고, 여러 Target Lease를 `await` 없는 하나의 MainActor 구간에서 기록합니다.
- Replay는 새 SessionID와 Generation으로 Lease를 교체합니다. 이전 Session이 늦게 정리돼도 Lease 전체가 일치하지 않으면 새 Lease를 해제할 수 없습니다.
- Target Cancel, Session Cancel, 정상 종료, 실패와 Target 해제는 자신이 가진 Lease만 조건부로 정리합니다.
- Registry는 주입 가능한 인스턴스로 구현했습니다. 프로세스 전역 또는 SwiftUI 환경별 소유 위치는 WBS-06에서 결정합니다.
- Runtime V2는 아직 공개 `play()` 경로에 연결하지 않았으며 Legacy Runtime이 기본 동작을 유지합니다.
- Binding과 Registry 전용 테스트 18개를 추가했고 Debug·Release 전체 93개 테스트와 iOS Demo Release 빌드가 통과합니다.

## 완료 조건

- Target 객체 없이 Compiler를 실행하고, MainActor Binding 단계에서만 Store를 해석합니다.
- Session과 Target 재생 소유권을 Lease 하나로 판정할 수 있습니다.
- Replay, Cancel, Target 해제 뒤 오래된 Session의 상태 쓰기가 차단됩니다.
- Target Store가 Player나 Scheduler를 eager하게 만들거나 강하게 소유하지 않습니다.
- 기존 `PulseTarget` 공개 문법과 Observation 기반 View 갱신이 유지됩니다.

## 롤백

V2 Registry와 Store 경로는 Feature Switch 뒤에 둡니다. Binding 또는 Lease 회귀가 발견되면 재생 진입을 Legacy `PulseTargetStorage`와 `MotionPlaybackSession`으로 돌립니다. 공개 `PulseTarget` 저장 구조를 변경한 PR은 Source Compatibility와 View 생명주기 테스트를 통과하기 전 병합하지 않습니다.

## 미결정 사항

- 기본 Runtime Coordinator를 프로세스 내부 단일 인스턴스로 둘지 SwiftUI 환경별 인스턴스로 둘지는 WBS-06에서 다중 Scene과 테스트 격리 요구를 확인한 뒤 확정합니다. WBS-04의 Registry는 전역 상태 없이 주입할 수 있습니다.
- Generation은 Target별 카운터 대신 Registry 전체에서 단조 증가하는 `UInt64`로 관리합니다.
- Registry의 Target Cancel 입력은 Store의 현재 Lease 또는 명시적인 Lease입니다. `PulseTarget.cancel()`을 V2 Registry에 전달하는 공개 Bridge는 WBS-06에서 Runtime 소유 위치와 함께 연결합니다.
