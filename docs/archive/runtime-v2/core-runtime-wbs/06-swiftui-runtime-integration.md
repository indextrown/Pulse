---
title: WBS-06 SwiftUI Runtime Integration
description: 새 Compiler, Session, Scheduler와 Presentation Gate를 기존 Pulse SwiftUI 공개 API에 연결합니다.
---

# WBS-06 SwiftUI Runtime Integration

## 요약

앞 Work Package에서 만든 코어 구성 요소를 실제 SwiftUI 재생 경로로 연결합니다. 사용자는 기존 `Pulse.play()`, `Timeline.play()`, `PulsePlayer`, `.pulseTarget(_:)` 문법을 그대로 사용하고, Feature Switch를 통해 Legacy와 Runtime V2 결과를 비교할 수 있습니다.

## 구현 결과

- 새 `CompiledPlaybackPlan`을 Binding, Lease, Presentation, Scheduler 순서로 실행합니다.
- `SwiftUIRenderer`가 Motion 경계에서만 `MotionValues`를 갱신합니다.
- 같은 Start Batch의 여러 Target을 하나의 MainActor 실행 구간에서 시작합니다.
- `Pulse.play()`, `Timeline.play()`, `PulsePlayer.play(_:on:)`을 Runtime V2에 연결합니다.
- Legacy와 V2의 최종값, 오류, Cancel, Replay 결과를 같은 입력으로 비교합니다.
- Demo 네 화면을 Runtime V2로 실행할 수 있습니다.

## 선행 작업

- [WBS-03 Clock과 Scheduler](03-clock-and-scheduler.md)
- [WBS-04 Target Binding과 Lease](04-target-binding-and-lease.md)
- [WBS-05 Presentation Gate](05-presentation-gate.md)

세 Work Package의 계약이 모두 끝나야 합니다. Integration 단계에서 Clock, 소유권, 표시 준비 계약을 새로 정의하지 않습니다.

## 설계서 참조

- [목표 아키텍처](../core-runtime-redesign-plan.md#목표-아키텍처)
- [SwiftUI Renderer 설계](../core-runtime-redesign-plan.md#swiftui-renderer-설계)
- [동시성 격리](../core-runtime-redesign-plan.md#동시성-격리)
- [실패와 취소 정책](../core-runtime-redesign-plan.md#실패와-취소-정책)

## 현재 구현과 교체 경계

SwiftUI 재생 경로는 내부 Feature Switch 뒤에서 Legacy와 Runtime V2로 나뉩니다.

- `Pulse+SwiftUI.swift`와 `PulsePlayer.swift`: 단일 Pulse를 `MotionPlaybackSession`에 전달합니다.
- `Timeline+SwiftUI.swift`: Schedule을 만들고 Target별 Track을 다시 구성한 뒤 Session을 시작합니다.

Legacy의 `MotionPlaybackSession`은 시간 대기와 `withAnimation`, Target Reset, 준비 장벽을 계속 담당합니다. Runtime V2는 같은 공개 호출을 다음 구성 요소로 나눠 처리합니다.

| 현재 책임 | V2 책임자 |
| --- | --- |
| Schedule 계산 | `PlaybackPlanCompiler` |
| Target 조회와 검증 | `TargetBindingResolver` |
| Replay와 Cancel 소유권 | `PlaybackSessionRegistry`와 Lease |
| 첫 상태 적용 | `SwiftUIRenderer.prime` |
| 최초 표시 준비 | `SwiftUIPresentationGate` |
| 시간 대기 | `PlaybackScheduler` |
| Start/End 값 적용 | `SwiftUIRenderer.render` |

## 범위

- Runtime V2 Orchestrator 또는 Session Factory
- SwiftUI Renderer
- 공개 재생 API의 내부 위임
- Pulse와 Timeline Snapshot 생성
- Runtime 오류를 기존 공개 의미로 변환
- Legacy/V2 비교 테스트
- Demo Runtime V2 연결

## 범위 밖

- 공개 DSL 문법 변경
- 새 Motion Property와 Easing Token
- UIKit Renderer
- Legacy 파일 삭제
- 최종 성능 승인
- Plan Cache, Background Compile, 전역 Scheduler

## 기술 설계

### 전체 재생 흐름

Runtime V2의 단일 진입 흐름은 다음과 같습니다.

```text
play request
  → capture Definition and Binding Snapshots
  → compile Definition Snapshot
  → resolve all Bindings
  → create Session and acquire Target Leases
  → prime first Motion values without animation
  → wait for required Presentation readiness
  → choose common Clock origin
  → run one Scheduler Task
  → render Start Batches
  → wait until totalDuration
  → release Leases and finish Session
```

Compile 또는 Binding이 실패하면 Prime 전에 종료합니다. Target 값이 일부만 바뀐 상태에서 재생을 거절하지 않습니다.

### Runtime Orchestrator

`PlaybackRuntime`이 구성 요소를 연결합니다. Session 생성은 기존 `PlaybackSessionRegistry`가 담당하므로 별도 Factory를 만들지 않습니다. Runtime의 책임은 다음으로 제한합니다.

- Definition과 Binding Snapshot 수집
- Compiler 호출
- Binding Resolver 호출
- Session 생성과 Registry 등록
- Prime 요청
- Presentation Readiness 연결
- Scheduler 시작

Orchestrator가 Timeline 관계를 직접 계산하거나 Store 값을 직접 수정하지 않습니다.

의존성은 생성자 또는 내부 Environment로 주입합니다.

```text
compiler
sessionRegistry
presentationGate
clockFactory
renderer
```

테스트는 각 의존성을 Spy 또는 Test Double로 바꿀 수 있어야 합니다. 기본 Runtime 구성만 시스템 Clock과 실제 SwiftUI Adapter를 사용합니다.

### SwiftUI Renderer Port

Core Runtime은 다음 의미의 Renderer Port에 의존합니다.

```text
prime(tracks, bindings, leases)
render(startBatch, bindings, leases)
```

Port는 SwiftUI 타입을 인자로 노출하지 않습니다. SwiftUI 구현이 `Motion`, 정규화 Duration, Binding을 읽고 `Animation`과 `Transaction`을 만듭니다.

### Prime 구현

`SwiftUIRenderer.prime`은 모든 Target Track의 첫 Motion 시작값을 적용합니다.

1. 각 Binding의 Lease가 현재 Session과 일치하는지 확인합니다.
2. Store의 기존 값을 `MotionValues()` Identity로 초기화합니다.
3. 첫 Motion의 모든 Start Value를 하나의 값에 적용합니다.
4. 모든 Target 값을 `Transaction(disablesAnimations: true)` 안에서 기록합니다.

Prime은 Target마다 별도 Task를 만들지 않습니다. 한 MainActor 동기 구간에서 처리합니다.

### Start Batch 렌더링

Scheduler가 Batch를 전달하면 Renderer는 선언 순서대로 Motion을 처리합니다.

각 Motion은 다음 순서를 따릅니다.

1. Session과 Target Lease를 확인합니다.
2. Track의 첫 Motion인지 확인합니다.
3. 첫 Motion이 아니면 Start Value를 Animation 없이 적용합니다.
4. Compiler가 정규화한 Duration과 Easing으로 SwiftUI `Animation`을 만듭니다.
5. `withAnimation` 안에서 End Value를 한 번 기록합니다.

첫 Motion의 Start Value는 이미 Prime됐으므로 Batch 시작 시 다시 Reset하지 않습니다.

### 같은 Batch의 동시성

한 Batch 안의 Motion은 서로 다른 Target에 적용됩니다. 같은 Target에서 같은 시작 Offset의 양수 Duration Motion은 Compiler 충돌 검사에서 거절됩니다.

Renderer는 Batch 전체를 한 MainActor 실행 구간에서 처리합니다. Motion마다 Easing과 Duration이 다를 수 있으므로 각각의 `withAnimation`을 사용할 수 있지만 중간에 `await`하거나 Task를 만들지 않습니다.

시작 시각 편차는 WBS-07에서 계측합니다. 같은 Animation을 가진 Motion을 하나의 Transaction으로 합치는 최적화는 계측 필요성이 확인될 때만 검토합니다.

### MotionValues 쓰기

Property마다 Store를 갱신하지 않습니다. 로컬 `MotionValues` 복사본에 모든 Property를 적용한 뒤 Store에 한 번 기록합니다.

- 첫 Motion: Prime 1회, End Value 1회
- 이후 Motion: Start Value 1회, End Value 1회
- 중간 Frame: SwiftUI가 보간하며 Pulse는 쓰지 않습니다.

Motion에 없는 Property는 기존 `MotionValues` 값을 유지합니다. 다만 첫 Motion Prime은 현재 Legacy Reset 의미를 유지하기 위해 Identity에서 시작한 뒤 첫 Motion Start Value를 적용합니다.

### Animation Adapter

기존 `Easing+SwiftUI.swift`와 `Motion+SwiftUI.swift`의 공개 또는 내부 변환 책임을 유지합니다.

- Core Plan은 `SwiftUI.Animation`을 저장하지 않습니다.
- Bezier와 Spring Token 값은 바꾸지 않습니다.
- Compiler가 정규화한 Duration을 Adapter에 전달합니다.
- `Motion.swiftUIAnimation`이 Duration을 다시 선택하지 않도록 내부 경로를 하나로 만듭니다.

### Pulse 재생 연결

`Pulse(target: PulseTarget) { ... }.play()`는 다음 Snapshot을 만듭니다.

- Definition: Pulse의 TargetID와 Motion 배열
- Binding: Pulse에 연결된 weak Target Store 참조

TargetID만 가진 `Pulse(target: TargetID)`는 직접 `play()`할 수 없다는 기존 계약을 유지합니다. Schedule 생성에는 사용할 수 있습니다.

### Timeline 재생 연결

`Timeline.play()`는 Tree를 한 번 순회해 Definition과 Binding Snapshot을 만듭니다. 기존처럼 Schedule 생성 후 다시 Target별 Motion Dictionary를 만들지 않습니다.

- 같은 TargetID에 같은 Store가 반복되면 하나의 Binding으로 정규화합니다.
- 같은 TargetID에 서로 다른 Store가 연결되면 Session을 시작하지 않습니다.
- Plan이 요구하는 모든 Binding이 있어야 합니다.
- Target별 Track과 Start Batch는 Compiler 결과를 그대로 사용합니다.

### PulsePlayer Facade

`PulsePlayer`는 공개 호환 타입으로 유지합니다. 내부에 eager `MotionPlaybackSession`을 소유하지 않고 Runtime Orchestrator를 호출합니다.

`play(_:on:)`은 기존처럼 TargetID 불일치를 throw합니다. `cancel(target:)`은 Registry의 Active Lease를 찾아 Target별 Cancel을 전달합니다.

사용자가 `PulsePlayer`를 직접 만들지 않아도 `Pulse.play()`와 `Timeline.play()`가 같은 Runtime 경로를 사용합니다.

### 편의 play 오류 정책

`Pulse.play()`와 `Timeline.play()`는 기존 non-throwing 문법을 유지합니다.

- Compile 또는 개발자 Binding 오류: Debug assertion 후 재생하지 않습니다.
- Target 해제: 정상 생명주기로 보고 조용히 반환합니다.
- Session 생성 실패: Target 값을 바꾸지 않고 반환합니다.
- 부분 재생: 허용하지 않습니다.

구조화된 오류가 필요한 내부 테스트와 `PulsePlayer` throwing 경로는 구체적인 오류를 전달합니다.

### Feature Switch 전환 순서

1. Unit Test에서 V2를 명시적으로 선택합니다.
2. Legacy와 V2 결과 비교 테스트를 실행합니다.
3. Demo 공유 Scheme의 `PULSE_RUNTIME=v2` 환경값으로 V2를 선택해 수동 검증합니다.
4. WBS-07 성능과 시각 회귀를 통과하기 전까지 패키지 기본값은 Legacy로 둡니다.
5. WBS-07 통과 뒤 기본값을 V2로 바꿉니다.
6. WBS-08에서 Feature Switch와 Legacy 분기를 제거합니다.

### Actor 경계

| 작업 | 격리 |
| --- | --- |
| Definition 값 검증과 Compile | 특정 Actor에 격리하지 않습니다. |
| SwiftUI Binding Snapshot 수집 | MainActor |
| Binding Resolver와 Lease 획득 | MainActor |
| Target Prime과 Render | MainActor |
| Presentation Gate | MainActor |
| Scheduler Task 생성과 Session 상태 전이 | MainActor |
| Clock 대기 | 비동기 대기이며 Main Thread를 점유하지 않습니다. |

모든 `await` 뒤에는 Session과 Lease를 다시 확인합니다.

## 예상 파일 변경

### 추가

- `Sources/Pulse/Runtime/PlaybackRuntimeV2.swift`
- `Sources/Pulse/SwiftUI/SwiftUIRenderer.swift`
- `Tests/PulseTests/SwiftUIRendererTests.swift`
- `Tests/PulseTests/RuntimeV2IntegrationTests.swift`
- `Demo/PulseDemo/PulseDemo.xcodeproj/xcshareddata/xcschemes/PulseDemo.xcscheme`

### 수정

- `Sources/Pulse/Pulse.swift`
- `Sources/Pulse/Runtime/PlaybackRuntimeMode.swift`
- `Sources/Pulse/Runtime/PlaybackSession.swift`
- `Sources/Pulse/Runtime/PlaybackSessionRegistry.swift`
- `Sources/Pulse/SwiftUI/Timeline+SwiftUI.swift`
- `Sources/Pulse/SwiftUI/PulsePlayer.swift`
- `Sources/Pulse/SwiftUI/PulseTarget.swift`
- `Sources/Pulse/SwiftUI/SwiftUITargetStore.swift`
- `Sources/Pulse/SwiftUI/View+PulseTarget.swift`

### 삭제

없습니다. Legacy 재생 파일은 WBS-08까지 유지합니다.

## 구현 체크리스트

- [x] Runtime Orchestrator와 의존성 주입 경계를 구현합니다.
- [x] SwiftUI Renderer Port와 Adapter를 구현합니다.
- [x] 여러 Target을 하나의 Transaction으로 Prime합니다.
- [x] Start Batch를 한 MainActor 구간에서 렌더링합니다.
- [x] 이후 Motion Start Value와 End Value 적용을 분리합니다.
- [x] Compiler Duration을 SwiftUI Animation Adapter에 전달합니다.
- [x] `Pulse.play()`를 V2에 연결합니다.
- [x] `Timeline.play()`를 V2에 연결하고 Track 재조립을 제거합니다.
- [x] `PulsePlayer`를 Runtime Orchestrator Facade로 바꿉니다.
- [x] 기존 오류 의미와 Target 해제 정책을 연결합니다.
- [x] Feature Switch로 Legacy와 V2를 선택할 수 있게 합니다.

## 검증 체크리스트

- [x] WBS-01 공개 DSL Compile Fixture가 수정 없이 통과합니다.
- [x] 같은 Pulse 입력에서 Legacy와 V2의 최종 `MotionValues`가 같습니다.
- [x] 같은 Timeline 입력에서 Legacy와 V2의 시작 순서와 최종값이 같습니다.
- [x] 첫 Motion의 Start Value가 Animation 없이 먼저 적용됩니다.
- [x] 같은 Start Batch의 Target 사이에 Task 또는 await 경계가 없습니다.
- [x] Replay 뒤 이전 Animation과 Scheduler가 최종값을 덮어쓰지 않습니다.
- [x] Target Cancel이 현재 값을 유지하고 이후 Event만 멈춥니다.
- [x] 일부 Target 해제 뒤 Crash 없이 나머지 정책을 따릅니다.
- [x] Binding 또는 Compile 실패 시 Target을 부분 Prime하지 않습니다.
- [x] Demo 네 화면이 공유 Scheme에서 Runtime V2로 빌드됩니다.

## 검증 근거

- `swift test`: 18개 Suite, 115개 Test 통과
- `RuntimeV2IntegrationTests`: Prime, Gate 대기, Cancel, Replay, Target 해제, Binding 실패와 공개 API 위임 검증
- `SwiftUIRendererTests`: 다중 Target Prime, 후속 Motion 경계, 오래된 Lease의 부분 쓰기 차단 검증
- `xcodebuild`: `PulseDemo` Debug iOS Simulator 빌드 통과
- Demo 공유 Scheme: `PULSE_RUNTIME=v2`를 설정해 네 Timeline 화면을 같은 공개 DSL로 실행

## Demo 확인 항목

- Timeline Preview의 Serial 관계가 선언 순서대로 보입니다.
- Timeline Preview의 Parallel + Delay가 겹치는 시간표를 유지합니다.
- Success Timeline의 아이콘, 텍스트, 상세 행, 버튼이 계획한 Offset에서 시작합니다.
- 첫 진입과 Replay가 같은 시작 상태와 Property 순서를 보입니다.
- 빠르게 Replay를 반복해도 이전 재생이 되살아나지 않습니다.
- 상세 화면을 닫은 뒤 Target과 Session이 해제됩니다.

## 완료 조건

- 기존 공개 SwiftUI 코드가 바뀌지 않은 채 Runtime V2로 재생됩니다.
- Compiler, Binding, Presentation, Scheduler, Renderer 책임이 서로 침범하지 않습니다.
- 기존 단위 테스트와 V2 통합 테스트가 통과합니다.
- Demo 네 화면에서 첫 진입, Replay, Cancel, 재진입이 정상입니다.
- Legacy와 V2를 Feature Switch로 비교할 수 있으며 기본 전환은 아직 되돌릴 수 있습니다.

## 롤백

Runtime V2 연결은 하나의 내부 진입점 뒤에 둡니다. 오류가 발견되면 기본 Feature Switch를 Legacy로 돌리고 공개 API 코드는 유지합니다. Renderer와 Orchestrator PR은 Legacy 삭제 PR과 분리해 독립적으로 되돌릴 수 있어야 합니다.

## 미결정 사항

- 같은 Animation 구성을 가진 Batch Motion을 하나의 SwiftUI Transaction으로 합칠지는 WBS-07 시작 편차와 Body Update 측정 뒤 결정합니다.
- 첫 연결은 MainActor의 프로세스 단위 `PlaybackRuntime.shared`를 사용합니다. Scene별 분리가 필요한지는 WBS-07의 다중 Window 계측 뒤 결정합니다.
- V2를 기본값으로 바꾸는 정확한 커밋은 WBS-07의 필수 성능·시각 기준을 모두 통과한 뒤 정합니다.
