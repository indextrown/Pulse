---
title: WBS-05 Presentation Gate
description: Target의 초기 상태와 첫 화면 갱신을 표시 주기 단위로 동기화하고 Target별 전환·Frame 대기를 제거합니다.
---

# WBS-05 Presentation Gate

## 요약

`.hidden` Target의 완성 상태가 먼저 보이는 문제를 막으면서 Navigation 전환 완료를 기다리는 지연을 제거합니다. 같은 표시 주기에 Mount된 Target은 하나의 Presentation Start 결정을 공유합니다. 활성 Container Transition에서는 전환과 함께 시작하고, 전환이 없는 화면에서만 다음 Frame Boundary를 기다립니다.

## 구현 결과

- `.hidden` 초기값을 View의 첫 `body`부터 적용합니다.
- Session은 첫 Motion의 Opacity, Scale, Translate 시작값을 Animation 없이 Prime합니다.
- 같은 표시 주기의 Target은 Presentation Task 하나를 공유합니다.
- 활성 Container Transition에서는 추가 Frame 없이 Scheduler를 시작합니다.
- Target별 ViewController Tree 탐색과 전환 완료 대기를 제거합니다.
- Target별 `.task`, Callback, `CADisplayLink` 생성을 공유 Gate로 대체합니다.
- Root, NavigationStack, Sheet, Tab, 조건부 삽입에서 같은 준비 규칙을 사용합니다.

## 선행 작업

- [WBS-04 Target Binding과 Lease](04-target-binding-and-lease.md)

Presentation Gate는 Target Store의 Presentation State와 Session Lease를 사용합니다. Store와 Session 상태 계약이 확정되기 전에는 준비 신호의 소유자를 정할 수 없습니다.

## 설계서 참조

- [Presentation Gate 설계](../core-runtime-redesign-plan.md#presentation-gate-설계)
- [Target Store와 소유권 설계](../core-runtime-redesign-plan.md#target-store와-소유권-설계)
- [SwiftUI Renderer 설계](../core-runtime-redesign-plan.md#swiftui-renderer-설계)
- [Timeline 최초 진입 애니메이션 동기화](../timeline-initial-playback-troubleshooting.md)

## 현재 구현과 문제점

현재 `.hidden` Target의 준비 과정은 다음 위치에 나뉩니다.

- `PulseTargetStorage`: 준비 여부와 대기 Callback 한 개를 보관합니다.
- `PulseTargetModifier`: View별 `.task`를 만들고 임시 Opacity Gate를 적용합니다.
- `PulseInitialPresentationBarrier`: iOS ViewController Tree에서 활성 Transition Coordinator를 찾습니다.
- `DisplayRefreshWaiter`: Target별로 `CADisplayLink`를 만들 수 있습니다.
- `MotionPlaybackSession`: 모든 Target이 준비됐는지 Set 전체를 반복 비교합니다.

현재 `refreshCount`가 0이면 DisplayLink 대기는 생략되지만, ViewController 전환 탐색과 Target별 준비 경로는 남습니다. 값을 0과 1 사이에서 바꾸는 방식은 특정 Demo 증상을 조절할 뿐 준비 책임을 단순화하지 못합니다.

## 범위

- `SwiftUIPresentationGate`
- `SwiftUIFrameBoundaryProvider`
- `SwiftUIContainerTransitionProvider`
- Target Mount와 Unmount 전달
- Target Store Presentation State
- Session Readiness Counter
- 첫 Motion Prime과 Frame Boundary 순서
- Root, NavigationStack, Sheet, Tab, 조건부 View 검증
- 기존 Target별 Barrier 제거를 위한 V2 경로

## 범위 밖

- Navigation 전환 진행률 제어
- 전환 완료 후에만 Motion을 시작하는 기능
- UIKit 전용 Renderer
- Layout 측정 완료 보장
- 이미지·네트워크 데이터 로딩 완료 보장
- Motion의 전체 시간표 계산

## 기술 설계

### 해결할 두 문제를 분리합니다

최초 표시 문제에는 서로 다른 두 조건이 있습니다.

1. 첫 화면에서 View가 완성 상태로 보이지 않아야 합니다.
2. 여러 Target이 같은 시간표 Origin을 공유해야 합니다.

첫 번째는 Target Store의 초기값과 Prime이 해결합니다. 두 번째는 Presentation Gate와 Session Readiness가 해결합니다. Navigation 전환 완료 여부는 두 조건의 필수 입력이 아닙니다.

### 초기값 계약

`PulseTarget(.hidden)`은 Store 생성 시 `MotionValues(opacity: 0)`을 가집니다. `.pulseTarget(_:)`은 View의 첫 `body`부터 Store 값을 적용합니다.

별도의 임시 `.opacity(isInitialPresentationReady ? 1 : 0)`를 중첩하지 않습니다. 중복 Opacity Layer는 실제 Motion Opacity와 준비 상태를 섞고, Offset 또는 Scale Animation과 결합할 때 시각적 흐림을 분석하기 어렵게 만듭니다.

`.visible`은 Identity `MotionValues`로 시작합니다. 기존 공개 의미를 유지합니다.

### Prime

Binding과 Lease 획득을 끝낸 Session은 Presentation을 기다리기 전에 각 Target Track의 첫 Motion 시작값을 Store에 적용합니다.

```text
resolve bindings
  → acquire leases
  → prime all targets without animation
  → await presentation readiness
  → choose common origin
  → start scheduler
```

Prime은 다음 원칙을 지킵니다.

- 모든 Target을 하나의 `Transaction(disablesAnimations: true)` 안에서 갱신합니다.
- 첫 Motion이 선언한 모든 Property 시작값을 적용합니다.
- Property마다 따로 Observation 값을 쓰지 않습니다.
- Lease가 유효한 Store만 갱신합니다.
- 하나라도 필수 Store가 해제됐다면 부분 Prime 뒤 재생하지 않도록 Binding과 Lease를 Prime 전에 확정합니다.

Prime 자체의 SwiftUI 상태 쓰기는 WBS-06 Renderer가 구현하고, Gate는 Prime 완료 뒤의 표시 준비만 관리합니다.

### Presentation State

Target Store는 다음 상태를 가집니다.

```text
unmounted
  → mountedWaitingForPresentation
  → ready
  → unmounted
```

- `.visible` Target은 Mount 즉시 Ready로 처리할 수 있습니다.
- `.hidden` Target은 Mount 후 선택된 Presentation Start 경계를 지나야 Ready가 됩니다.
- Unmount되면 Ready 상태를 유지하지 않습니다. 같은 Store가 다시 Mount되면 새 표시 주기로 처리합니다.
- 하나의 Store가 여러 Adapter에 연결되면 Mount Token 또는 Adapter Count로 실제 Mount 수를 추적합니다.

### Mount Token

View Adapter는 `TargetID`만으로 Mount를 구분하지 않습니다. 같은 Target Store가 조건부 View 교체나 여러 View에 연결될 수 있으므로 각 modifier 생명주기에 고유 Mount Token을 사용합니다.

```text
mount(targetStore, mountToken)
unmount(targetStore, mountToken)
```

Store의 마지막 Mount Token이 제거될 때만 `unmounted`로 전이합니다. Binding Resolver는 같은 TargetID에 서로 다른 Store가 연결되는 상황을 별도로 거절합니다.

### Presentation Gate 상태

Gate는 MainActor에서 다음 상태를 관리합니다.

```text
pendingTargets
readyTargets
inFlightPresentationTask
waitersByTarget
```

- `pendingTargets`: 다음 Presentation Start 결정을 기다릴 Target입니다.
- `readyTargets`: 현재 Mount 주기에서 준비된 Target입니다.
- `inFlightPresentationTask`: Pending Batch가 공유하는 전환 또는 Frame 대기입니다.
- `waitersByTarget`: 특정 Target 집합을 기다리는 Session Readiness에 완료를 알립니다.

Gate는 Target 값을 변경하지 않습니다. Target의 준비 상태와 시작 경계 선택만 관리합니다.

### Ready Batch

Target이 등록되면 Pending에 추가합니다. 실행 중인 Presentation Task가 없다면 하나를 만듭니다.

Task는 다음 순서로 처리합니다.

1. 현재 Pending Target을 Snapshot으로 가져옵니다.
2. Snapshot을 Pending에서 제거합니다.
3. 활성 Container Transition의 alongside 시작 구간을 확인합니다.
4. 활성 전환이 없을 때만 다음 Frame Boundary를 기다립니다.
5. 아직 Mount 상태인 Target만 Ready로 바꿉니다.
6. 해당 Target을 기다리는 Session에 준비 신호를 전달합니다.
7. Presentation Task 참조를 정리합니다.
8. 처리 중 새 Pending이 생겼다면 다음 Presentation Task를 시작합니다.

시작 경계를 기다리는 동안 새로 Mount된 Target은 현재 Snapshot에 억지로 합치지 않고 다음 Batch로 보냅니다. 이 규칙으로 Presentation Task가 처리하는 Target 집합을 결정론적으로 유지합니다.

### Container Transition Provider

```text
ContainerTransitionProvider
  └── awaitActiveTransitionStart() async
```

iOS Provider는 현재 ViewController 계층의 활성 `UIViewControllerTransitionCoordinator`를 표시 Batch당 한 번 찾습니다. Coordinator가 있으면 `animate(alongsideTransition:completion:)`의 animation 구간에서 Batch를 시작합니다. 전환 완료는 기다리지 않습니다.

SwiftUI의 `onAppear`가 UIKit의 전환 생성보다 먼저 호출될 수 있으므로, 즉시 확인했을 때 Coordinator가 없으면 다음 Main RunLoop 기회에서 한 번 더 확인합니다. 활성 전환이 없으면 `.unavailable`을 반환해 Frame Boundary 경로로 이동합니다. 활성 전환이 있으나 등록이 거절되면 추가 Frame을 기다리지 않고 즉시 시작합니다.

### Frame Boundary Provider

```text
FrameBoundaryProvider
  └── nextFrame() async
```

iOS와 macOS Adapter는 실제 화면 갱신 신호를 한 번 제공합니다. 구현은 플랫폼에서 사용할 수 있는 DisplayLink API를 감싸되 Target마다 인스턴스를 만들지 않습니다.

Test Provider는 수동으로 Frame을 진행합니다. 테스트는 다음 상태를 명확히 나눕니다.

- Mount 전
- Mount 후, Frame 전
- Frame 진행 후
- Unmount 후

### Frame 횟수 정책

활성 Container Transition이 없을 때 Gate의 기본 계약은 공유된 다음 Frame Boundary 한 번입니다. `refreshCount` 정수 설정은 제거합니다.

이유는 다음과 같습니다.

- 초기 `MotionValues`와 Prime 결과가 SwiftUI Graph에 반영될 기회를 명시적으로 구분합니다.
- Root와 조건부 삽입은 같은 Frame 규칙을 사용합니다.
- 테스트가 Frame 전후 상태를 수동으로 판정할 수 있습니다.
- 여러 Target이 Frame Waiter 하나를 공유하므로 Target 수만큼 지연이나 객체가 늘지 않습니다.

실기기 계측에서 NavigationStack의 다음 Frame 대기는 첫 Motion을 Push 전환 내부에서 34.2~37.7ms 늦게 시작시켰습니다. NavigationStack은 Container Transition 경로를 사용하고, Root·Tab·조건부 삽입에서만 Frame Provider 정책을 유지합니다. Target별 0/1 상수로 되돌리지 않습니다.

### Session Readiness

Session은 Plan이 요구하는 Target 집합 중 Presentation 대기가 필요한 수를 계산합니다.

```text
remainingTargetCount
readyTargetIDs
```

- 이미 Ready인 Target은 Count에 포함하지 않습니다.
- 같은 Target의 중복 준비 신호는 한 번만 반영합니다.
- 매 신호마다 두 Set 전체가 같은지 비교하지 않습니다.
- 남은 Count가 0이 되는 순간 Session을 `scheduled`로 전이합니다.
- 기다리는 동안 Cancel되면 Gate Waiter를 제거합니다.

Target 준비 처리의 전체 시간복잡도는 O(t), 추가 공간은 O(t)입니다.

### 재생 요청과 Mount 순서

두 순서를 모두 지원합니다.

#### 재생 요청이 먼저인 경우

Session은 Binding과 Lease를 검증하고 Target을 Prime합니다. 아직 Mount되지 않은 `.hidden` Target은 Gate에 Waiter를 등록하고 Mount 신호를 기다립니다.

#### Mount가 먼저인 경우

Gate는 Target을 다음 Frame에서 Ready로 만듭니다. 이후 재생 요청은 Ready 상태를 확인하고 불필요한 Frame을 다시 기다리지 않습니다. Replay는 같은 Mount 주기 안에서 즉시 Prime한 뒤 새 Scheduler Origin을 정할 수 있습니다.

### Unmount와 취소

- 시작 경계 전 Unmount: Pending에서 제거하고 해당 Mount Token을 무효화합니다.
- Ready 후 Unmount: Ready 상태를 제거하고 Store를 `unmounted`로 바꿉니다.
- Session 대기 중 Target 해제: WBS-04 정책에 따라 Session을 실패 또는 종료합니다.
- Session Cancel: Gate Waiter를 제거하고 Presentation Task는 다른 Target이 기다리면 유지합니다.
- Pending Target이 하나도 없으면 in-flight Presentation Task를 취소할 수 있습니다.

### 제거할 Legacy 동작

V2 경로에서는 다음을 사용하지 않습니다.

- `UIViewControllerTransitionCoordinator` Completion 대기
- Target별 활성 `UIWindow` 검색과 ViewController Tree 순회
- Target별 `DisplayRefreshWaiter`
- Target Store의 단일 `readyForPlaybackAction`
- View modifier의 준비용 추가 Opacity Layer
- Target마다 필요한 Set 전체 비교

Legacy 기본 경로가 유지되는 동안 파일은 남겨두고 WBS-08에서 삭제합니다.

## 예상 파일 변경

### 추가

- `Sources/Pulse/SwiftUI/SwiftUIPresentationGate.swift`
- `Sources/Pulse/SwiftUI/SwiftUIFrameBoundaryProvider.swift`
- `Sources/Pulse/SwiftUI/SwiftUIContainerTransitionProvider.swift`
- `Sources/Pulse/SwiftUI/TargetMountToken.swift`
- `Sources/Pulse/Runtime/PlaybackReadiness.swift`
- `Tests/PulseTests/PresentationGateTests.swift`
- `Tests/PulseTests/TestFrameBoundaryProvider.swift`
- `Tests/PulseTests/TestContainerTransitionProvider.swift`

### 수정

- `Sources/Pulse/SwiftUI/SwiftUITargetStore.swift`
- `Sources/Pulse/SwiftUI/View+PulseTarget.swift`

### 삭제

WBS-08에서 다음 Legacy 파일과 필드를 삭제합니다.

- `PulseInitialPresentationBarrier.swift`
- `DisplayRefreshWaiter`
- `readyForPlaybackAction`
- Legacy `PlaybackReadinessBarrier`

## 구현 체크리스트

- [x] Target Store에 Presentation State와 Mount Token 추적을 추가합니다.
- [x] View modifier가 Mount와 Unmount를 Gate에 전달합니다.
- [x] 공유 `FrameBoundaryProvider`를 구현합니다.
- [x] 공유 `ContainerTransitionProvider`를 구현합니다.
- [x] Pending과 Ready Batch 상태를 구현합니다.
- [x] Frame 대기 중 새 Target을 다음 Batch로 분리합니다.
- [x] Session Readiness Counter와 중복 신호 방지를 구현합니다.
- [x] 재생 요청이 Mount보다 빠른 경로를 구현합니다.
- [x] Mount가 재생 요청보다 빠른 경로를 구현합니다.
- [x] Cancel, Unmount, Target 해제 정리를 구현합니다.
- [x] V2 Gate가 Target별 Navigation 탐색과 추가 Opacity 상태를 소유하지 않게 합니다.
- [x] 활성 Container Transition에서 Frame 대기 없이 시작합니다.

## 검증 체크리스트

- [x] `.visible` Target은 Mount 뒤 즉시 Ready입니다.
- [x] `.hidden` Target은 Mount 후 Frame 전까지 Ready가 아닙니다.
- [x] `.hidden` 초기 Opacity가 첫 `body`부터 0입니다.
- [x] 같은 표시 주기의 Target이 Frame Provider 호출 하나를 공유합니다.
- [x] 같은 표시 주기의 Target이 Container Transition 확인 하나를 공유합니다.
- [x] 활성 전환에서는 Frame Provider를 호출하지 않습니다.
- [x] 전환 등록이 거절돼도 Frame 지연을 추가하지 않습니다.
- [x] Frame 뒤 Batch의 모든 Target이 Ready가 됩니다.
- [x] Frame 처리 중 등록한 Target은 다음 Batch에서 Ready가 됩니다.
- [x] Unmount된 Target은 Ready로 전이하지 않습니다.
- [x] 중복 Mount와 Unmount가 Store 상태를 잘못 초기화하지 않습니다.
- [x] Cancel된 준비 Task의 Waiter가 남지 않습니다.
- [x] Frame 대기 중 해제된 Store를 강하게 보관하지 않고 Waiter를 실패시킵니다.
- [x] Ready Target의 Replay는 Frame을 다시 기다리지 않습니다.
- [x] Target 10,000개의 중복 준비 신호를 Target당 한 번만 반영합니다.

## WBS-06 통합 검증으로 이관

다음 항목은 Gate 자체가 아니라 Renderer와 Runtime Orchestrator 연결이 필요하므로
[WBS-06 SwiftUI Runtime Integration](06-swiftui-runtime-integration.md)에서 검증합니다.

- [x] Prime한 Scale과 Translate가 Animation 없이 먼저 적용됩니다.
- [ ] Root, NavigationStack, Sheet, Tab, 조건부 삽입에서 완성 상태가 먼저 보이지 않습니다.
- [x] Navigation 전환 완료를 기다리지 않고 전환과 함께 재생할 수 있습니다.
- [x] V2 공개 재생 경로에서 Legacy 준비용 추가 Opacity Layer를 사용하지 않습니다.

## Demo 확인 항목

WBS-05에서는 Runtime V2를 공개 재생 경로에 연결하지 않으므로 Demo의 시각 동작은
의도적으로 바뀌지 않습니다. WBS-06에서 다음 화면을 Runtime V2로 연결한 뒤 첫 진입,
Replay, 뒤로 이동 후 재진입을 확인합니다.

- Timeline Preview · Serial
- Timeline Preview · Parallel
- Success Timeline · Serial
- Success Timeline · Parallel

확인할 증상은 다음과 같습니다.

- 콘텐츠가 완성 상태로 나타났다가 사라지지 않습니다.
- 제목이 준비용 Opacity와 Translate의 중복 Layer 때문에 흐려지지 않습니다.
- 성공 아이콘의 원 상단이 초기 Layout 또는 Scale 상태에서 잘리지 않습니다.
- 여러 Target이 눈에 띄는 시차 없이 같은 시간표를 시작합니다.
- Replay가 첫 진입과 같은 Property 순서를 사용합니다.

## 완료 조건

- Presentation Gate는 Target마다 ViewController Tree나 화면 전환 Coordinator를 탐색하지 않습니다.
- 표시 Batch는 활성 Container Transition을 한 번만 확인합니다.
- 같은 표시 주기의 Target이 Frame Waiter 하나를 공유합니다.
- Mount Token이 Unmount와 재진입 사이의 오래된 Frame 응답을 무효화합니다.
- 준비 신호는 Target당 한 번만 반영하고 남은 Target 수가 0일 때 대기를 끝냅니다.
- Cancel과 Target 해제 뒤 Waiter와 강한 Store 참조가 남지 않습니다.
- Legacy 기본 경로와 공개 DSL Compile 계약이 유지됩니다.

## 롤백

Feature Switch가 Legacy일 때 기존 `PulseInitialPresentationBarrier`를 유지합니다. V2 Gate가 특정 화면 진입에서 회귀하면 V2 재생 연결만 끄고 Legacy 표시 경로로 되돌립니다. Frame 횟수만 임시로 바꿔 증상을 숨기지 않고 Mount, Prime, Ready 순서를 로그와 테스트로 먼저 확인합니다.

## 미결정 사항

- macOS Frame Boundary는 최소 지원 버전인 macOS 14의 `NSScreen.displayLink`를 사용하고 한 Frame 뒤 즉시 해제합니다.
- 첫 구현은 MainActor의 공유 Gate 하나를 사용합니다. 여러 Window나 서로 다른 Display에서 Gate를 분리할 필요가 있는지는 WBS-07 계측 결과로 결정합니다.
- Layout 측정 결과가 필요한 Motion은 현재 범위에 없으므로 별도 Layout Readiness를 만들지 않습니다. 실제 Property 요구가 생기면 새 Work Package로 분리합니다.
