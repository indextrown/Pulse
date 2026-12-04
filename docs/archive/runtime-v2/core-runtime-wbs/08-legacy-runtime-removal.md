---
title: WBS-08 Legacy Runtime 제거
description: Runtime V2 검증이 끝난 뒤 중복 재생 경로, Feature Switch, Target별 Task와 표시 Barrier를 안전하게 제거합니다.
---

# WBS-08 Legacy Runtime 제거

## 요약

Runtime V2가 계약, 성능, 시각 검증을 모두 통과한 뒤 Legacy Runtime과 전환용 Feature Switch를 제거합니다. 공개 DSL과 Schedule Facade는 유지하고 내부 실행 경로만 하나로 만듭니다.

## 구현 결과

- `Pulse.play()`, `Timeline.play()`, `PulsePlayer`가 Runtime V2만 사용합니다.
- Target별 Task와 상대 시간 대기 구현을 삭제합니다.
- Target별 Presentation Callback, ViewController 전환 탐색, DisplayLink Waiter를 삭제합니다.
- O(n²) 충돌 검사와 재생 시점 Track 재조립을 삭제합니다.
- Runtime Feature Switch와 Legacy/V2 분기를 삭제합니다.
- 공개 Schedule과 오류 타입은 V2 Compiler를 읽는 Facade로 유지합니다.

## 선행 작업

- [WBS-07 Performance와 Regression](07-performance-and-regression.md)

WBS-07 판정이 `Ready`이고 Runtime V2가 기본 경로로 검증된 뒤에만 시작합니다. `Revise` 또는 미측정 상태에서 Legacy를 삭제하지 않습니다.

## 설계서 참조

- [호환성 Facade로 유지할 공개 API](../core-runtime-redesign-plan.md#호환성-facade로-유지할-공개-api)
- [롤백 전략](../core-runtime-redesign-plan.md#롤백-전략)
- [설계서 관리 원칙](../core-runtime-redesign-plan.md#설계서-관리-원칙)

## 삭제 전 필수 조건

다음 조건을 모두 확인합니다.

- WBS-01 Compile Fixture와 Golden Data가 통과합니다.
- Runtime V2가 패키지 기본 경로로 동작합니다.
- WBS-03 Virtual Clock Scheduler Test가 통과합니다.
- WBS-04 Replay, Cancel, 해제와 Leak Test가 통과합니다.
- WBS-05 Presentation Gate 화면 매트릭스가 통과합니다.
- WBS-06 SwiftUI 통합 테스트가 통과합니다.
- WBS-07 구조적 성능 Gate와 시각 회귀 검증이 통과합니다.
- Legacy 기본값으로 되돌린 마지막 정상 커밋을 식별할 수 있습니다.

하나라도 충족하지 못하면 이 Work Package를 `보류`로 둡니다.

## 범위

- Legacy 재생 타입과 파일 삭제
- Legacy 분기와 Feature Switch 삭제
- 공개 Facade의 V2 단일 위임
- 사용하지 않는 Protocol, Typealias, Helper 정리
- 테스트의 Legacy/V2 이중 실행 제거
- 최종 단일 Runtime 회귀 검증

## 범위 밖

- 공개 DSL 이름 변경
- 공개 Schedule과 Error 삭제
- 새로운 Runtime 기능 추가
- 성능 최적화 추가
- Demo 디자인 변경
- 문서 전체 개편

## 기술 설계

### 제거 대상 목록

현재 코드와 전환 단계에서 생긴 Legacy 전용 요소를 다음 범주로 나눕니다.

#### Target별 재생

- `Sources/Pulse/SwiftUI/MotionPlaybackSession.swift`
- `PlaybackTrackMotion`
- `PlaybackTargetTrack`
- Target별 `playbackTasks`
- Target별 `playbackIDs`
- 상대 `Task.sleep` Loop
- Legacy `PlaybackReadinessBarrier`

#### Target Store의 Legacy 소유권

- Store의 eager `PulsePlayer`
- weak `activeSession` 직접 참조
- `performWhenReadyForPlayback`
- 단일 `readyForPlaybackAction`
- Legacy `PulsePlaybackSession`과 `PulsePlaybackTarget` 연결

#### 최초 표시 Barrier

- `Sources/Pulse/SwiftUI/PulseInitialPresentationBarrier.swift`
- 활성 Window와 ViewController Tree 탐색
- `UIViewControllerTransitionCoordinator` Completion 대기
- Target별 `DisplayRefreshWaiter`
- `refreshCount` 기반 정책
- modifier의 Legacy 준비용 추가 Opacity State

#### Timeline 재조립

- Legacy `TimelinePlaybackPlan`
- Schedule 뒤 `Dictionary(grouping:by:)`로 만드는 Target Track
- Schedule Motion을 `PlaybackTrackMotion`으로 다시 바꾸는 경로
- O(n²) `validateConflicts` 구현

#### 전환 장치

- `PlaybackRuntimeMode.legacy`
- Legacy/V2 선택 분기
- 테스트의 Runtime Mode 복원 Helper
- Legacy와 V2 결과를 동시에 계산하는 임시 비교 코드

실제 삭제 전에 `rg`로 각 Symbol의 참조를 다시 확인합니다. V2 타입이 같은 파일이나 Protocol 이름을 재사용했다면 파일 전체가 아니라 Legacy 구현만 제거합니다.

### 유지 대상 목록

다음 공개 API와 의미는 유지합니다.

- `Easing`, `Motion`, `MotionProperty`, `MotionValues`
- `TargetID`, `Pulse`, `Timeline`
- `PulseTarget`과 두 선언 방식
- `.pulseTarget(_:)`
- `Pulse.play()`와 `Timeline.play()`
- `PulsePlayer`와 throwing 재생 API
- `PulseSchedule`, `TimelineSchedule`
- `ResolvedMotion`, `ResolvedTimelineMotion`
- `PulseScheduleError`, `TimelineScheduleError`, `PulsePlayerError`
- Easing과 Motion의 SwiftUI Animation Adapter

Facade 구현이 짧아졌다는 이유로 공개 타입을 내부로 바꾸거나 접근 수준을 낮추지 않습니다.

### 삭제 순서

#### 1. V2 단일 진입점 고정

모든 공개 재생 API가 Runtime V2 Orchestrator를 호출하게 합니다. Feature Switch는 남겨두되 테스트에서 Legacy 경로를 선택하지 않는 상태로 전체 검증을 한 번 실행합니다.

#### 2. Legacy Schedule 알고리즘 제거

`PulseSchedule`과 `TimelineSchedule`이 V2 Compiler 결과만 읽도록 만듭니다. O(n²) 충돌 검사와 중복 Tree Resolver를 삭제합니다.

이 단계 뒤 WBS-01 Golden Data를 실행합니다.

#### 3. Legacy SwiftUI Session 제거

`MotionPlaybackSession`, Target별 Track 타입, 상대 대기 Loop를 삭제합니다. `PulsePlayer`와 편의 `play()`가 이 타입을 참조하지 않는지 확인합니다.

이 단계 뒤 Replay, Cancel, Target 해제 통합 테스트를 실행합니다.

#### 4. Legacy Presentation 제거

Target별 준비 Callback과 `PulseInitialPresentationBarrier`를 삭제합니다. View modifier는 V2 Mount/Unmount와 Store 값 적용만 담당하게 정리합니다.

이 단계 뒤 Presentation Gate Test와 Demo 첫 진입 매트릭스를 실행합니다.

#### 5. Store와 Protocol 정리

Target Store에서 eager Player, active Session 참조, Legacy Protocol Conformance를 제거합니다. V2 Lease와 Presentation State만 남깁니다.

이 단계 뒤 Memory와 해제 테스트를 실행합니다.

#### 6. Feature Switch 제거

Legacy Symbol 참조가 0개이고 V2 단일 경로가 전체 Gate를 통과하면 Runtime Mode와 분기를 삭제합니다.

이 단계 뒤 Clean Build와 전체 테스트, Demo 검증을 실행합니다.

### 단계별 빌드 가능성

각 삭제 단계는 별도 Commit으로 나눌 수 있지만 모든 Commit은 다음 조건을 지킵니다.

- Package가 Clean Build됩니다.
- 공개 DSL Compile Fixture가 통과합니다.
- 사용하지 않는 Legacy 타입을 다음 Commit이 필요하다는 이유로 깨진 상태로 두지 않습니다.
- 파일을 삭제하기 전에 모든 호출자를 V2로 옮깁니다.

### 테스트 정리

Legacy와 V2 결과를 비교하는 테스트는 목적에 따라 나눕니다.

- 공개 계약을 검증하는 테스트는 유지합니다.
- V2 내부 불변 조건 테스트는 유지합니다.
- Legacy 구현 세부사항만 확인하는 테스트는 삭제합니다.
- Legacy/V2 Mode를 반복하는 임시 비교 Loop는 단일 Runtime 계약 테스트로 바꿉니다.
- WBS-01 Baseline 수치는 역사적 근거로 남기되 CI가 Legacy 코드를 요구하지 않게 합니다.

### Dead Code 확인

삭제 후 다음 항목을 검색합니다.

- `legacy`
- `MotionPlaybackSession`
- `PlaybackReadinessBarrier`
- `PulseInitialPresentationBarrier`
- `DisplayRefreshWaiter`
- `readyForPlaybackAction`
- `refreshCount`
- Target별 `playbackTasks`
- 이전 `TimelinePlaybackPlan`

의도적으로 문서의 역사적 설명에 남긴 용어와 실제 Source 참조를 구분합니다.

### 롤백 단위

Legacy 제거는 Runtime V2 연결·성능 수정과 같은 Commit에 넣지 않습니다. 문제가 생기면 Legacy 제거 PR 전체를 Revert해 Feature Switch가 있던 마지막 상태로 돌아갈 수 있어야 합니다.

삭제 뒤 별도 기능을 추가하기 전에 한 번의 안정화 구간을 둡니다. 이 구간의 정확한 기간은 Release 계획이 정해질 때 결정합니다.

## 예상 파일 변경

### 삭제 후보

- `Sources/Pulse/SwiftUI/MotionPlaybackSession.swift`
- `Sources/Pulse/SwiftUI/PulseInitialPresentationBarrier.swift`

### 대폭 축소 또는 교체

- `Sources/Pulse/PlaybackRuntime.swift`
- `Sources/Pulse/PulseSchedule.swift`
- `Sources/Pulse/TimelineSchedule.swift`
- `Sources/Pulse/SwiftUI/PulsePlayer.swift`
- `Sources/Pulse/SwiftUI/PulseTarget.swift`
- `Sources/Pulse/SwiftUI/View+PulseTarget.swift`
- `Sources/Pulse/SwiftUI/Pulse+SwiftUI.swift`
- `Sources/Pulse/SwiftUI/Timeline+SwiftUI.swift`

### 삭제할 전환 파일

- WBS-01에서 추가한 Runtime Feature Switch 파일
- Legacy/V2 비교 전용 Test Helper

정확한 삭제 파일은 WBS-02부터 WBS-06의 실제 구현 위치를 기준으로 다시 확인합니다.

## 구현 체크리스트

- [ ] WBS-07 `Ready` 판정과 마지막 Legacy 정상 커밋을 확인합니다.
- [ ] 모든 공개 재생 API를 V2 단일 진입점으로 고정합니다.
- [ ] Legacy Schedule Resolver와 O(n²) 충돌 검사를 제거합니다.
- [ ] Target별 Playback Task와 상대 시간 Loop를 제거합니다.
- [ ] Legacy Readiness Barrier와 표시 Callback을 제거합니다.
- [ ] ViewController Tree 탐색과 DisplayRefresh Waiter를 제거합니다.
- [ ] Target Store의 eager Player와 Session 참조를 제거합니다.
- [ ] Runtime Feature Switch와 Legacy 분기를 제거합니다.
- [ ] Legacy 전용 테스트를 계약 중심 테스트로 정리합니다.
- [ ] Source와 Test의 Dead Symbol을 검색합니다.

## 검증 체크리스트

- [ ] Clean Build가 성공합니다.
- [ ] `swift test`가 통과합니다.
- [ ] 공개 DSL Compile Fixture가 통과합니다.
- [ ] Golden Schedule과 오류 결과가 유지됩니다.
- [ ] Replay, Cancel, Target 해제 테스트가 통과합니다.
- [ ] Virtual Clock Scheduler와 Presentation Gate 테스트가 통과합니다.
- [ ] WBS-07 구조적 성능 Gate가 계속 통과합니다.
- [ ] Demo 네 화면의 첫 진입과 Replay가 정상입니다.
- [ ] Legacy Source Symbol 참조가 0개입니다.
- [ ] 종료 뒤 Session, Task, Lease, Gate Waiter가 남지 않습니다.

## 완료 조건

- 패키지에 실제로 실행 가능한 Runtime 경로가 하나만 남습니다.
- 공개 DSL과 공개 Facade의 Source Compatibility가 유지됩니다.
- Target별 Task, 상대 시간 대기, Target별 Frame Waiter, O(n²) 충돌 검사가 제거됩니다.
- Feature Switch 없이 Runtime V2가 전체 자동·수동 검증을 통과합니다.
- Legacy 제거 PR 하나를 Revert하면 직전 안정 상태로 돌아갈 수 있습니다.

## 롤백

삭제 이후 심각한 회귀가 발견되면 Legacy 제거 PR 전체를 Revert합니다. 일부 Legacy 파일만 수동으로 복원해 V2와 섞지 않습니다. Revert 뒤 WBS-07 재현 시나리오를 추가하고 원인이 속한 Work Package에서 수정합니다.

## 미결정 사항

- Legacy 제거 뒤 안정화 기간과 Release Tag 시점은 실제 배포 계획에서 확정합니다.
- 역사적 Baseline 결과를 저장소에 계속 둘지 PR Artifact 링크로만 남길지는 Evidence 보존 정책을 정한 뒤 결정합니다.
- 공개 Schedule Facade의 장기 deprecation은 이번 Work Package에서 다루지 않습니다. 실제 사용자 요구와 다음 Major Version 계획이 있을 때 별도 승인합니다.
