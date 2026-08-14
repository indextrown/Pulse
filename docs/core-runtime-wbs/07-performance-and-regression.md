---
title: WBS-07 Performance와 Regression
description: Runtime V2의 알고리즘 복잡도, Task와 메모리 정리, SwiftUI 갱신, 최초 진입과 Replay의 시각 회귀를 검증합니다.
---

# WBS-07 Performance와 Regression

## 요약

Runtime V2가 구조적으로 단순해졌다는 사실을 테스트와 계측으로 확인합니다. 시간 측정만 비교하지 않고 알고리즘 비교 횟수, Task 수, Frame Waiter 수, 상태 쓰기 횟수, 종료 후 잔존 객체를 함께 검증합니다. 시각 검증은 WBS-01과 같은 Demo와 촬영 조건을 사용합니다.

## 구현 결과

- Compiler 입력 크기별 Benchmark와 복잡도 계측을 자동화합니다.
- Session당 Task 하나와 표시 Batch당 Frame Waiter 하나를 확인합니다.
- Replay와 Cancel 뒤 Session, Task, Closure, Lease가 남지 않는지 검사합니다.
- 같은 Start Batch의 실제 시작 편차와 SwiftUI Body Update 수를 측정합니다.
- 첫 진입과 Replay 영상을 Legacy Baseline과 비교합니다.
- Runtime V2를 기본 경로로 바꿀 수 있는지 객관적인 Gate로 판정합니다.

## 선행 작업

- [WBS-06 SwiftUI Runtime Integration](06-swiftui-runtime-integration.md)

Runtime V2 전체 경로가 연결되기 전에는 End-to-End 비용과 시각 결과를 측정할 수 없습니다.

## 설계서 참조

- [성능 목표](../core-runtime-redesign-plan.md#성능-목표)
- [테스트 전략](../core-runtime-redesign-plan.md#테스트-전략)
- [의도적으로 미루는 최적화](../core-runtime-redesign-plan.md#의도적으로-미루는-최적화)

## 현재 Baseline과 비교 대상

WBS-01에서 다음 Legacy 자료를 준비합니다.

- 10, 100, 1,000, 10,000 Motion Schedule 생성 시간
- 충돌이 없는 입력과 마지막 Motion에서 충돌하는 입력
- Target 수에 따른 Playback Task 수
- 숨겨진 Target 수에 따른 표시 준비 작업 수
- Replay 100회 뒤 남은 Session과 Task
- Demo 네 화면의 첫 진입과 Replay 영상
- Instruments의 Animation Hitch, Allocation, SwiftUI Update 기록

WBS-07은 같은 환경과 입력으로 Runtime V2를 측정합니다. 환경이 다르면 절대 시간은 직접 비교하지 않고 구조적 지표와 동일 환경 재측정을 우선합니다.

## 범위

- Compiler Benchmark
- 알고리즘 단계별 연산 수 계측
- Runtime Task와 Frame Waiter 계측
- Replay와 Cancel Stress Test
- Allocation과 해제 확인
- SwiftUI 상태 쓰기와 Body Update 확인
- Demo 시각 회귀 매트릭스
- V2 기본 전환 판정

## 범위 밖

- 필요성이 확인되지 않은 Plan Cache
- Background Compile
- 여러 Session 전역 통합
- Frame별 직접 보간
- Easing 수치 조정
- Demo 디자인 변경
- 기기별 절대 성능 보장 선언

## 기술 설계

### 검증을 두 층으로 나눕니다

성능 검증은 구조적 Gate와 실행 시간 비교를 분리합니다.

#### 구조적 Gate

환경과 무관하게 반드시 통과해야 합니다.

- 충돌 Validator 구간 비교 횟수는 최대 `n - t`입니다.
- Session당 Scheduler Task 생성 횟수는 1입니다.
- 같은 Presentation Batch의 Frame Provider 대기 횟수는 1입니다.
- Plan의 Motion은 Track과 Batch에 각각 한 번만 들어갑니다.
- 종료 뒤 Registry Session 수와 Active Lease 수는 0입니다.
- Cancel 뒤 Renderer 상태 쓰기 횟수는 증가하지 않습니다.

`n`은 Motion 수, `t`는 Motion이 하나 이상인 Target 수입니다.

#### 실행 시간과 시각 Gate

기기, OS, Build 구성에 영향을 받으므로 WBS-01과 같은 환경에서 비교합니다.

- Compile 시간 증가 곡선
- Session 준비 시간
- 같은 Batch의 Target 시작 편차
- 첫 진입 Animation Hitch
- SwiftUI Body Update 수
- Replay 뒤 Allocation 잔존량

### Benchmark 환경 기록

모든 결과에는 다음 메타데이터를 붙입니다.

| 항목 | 기록 내용 |
| --- | --- |
| Source | 커밋 SHA와 Runtime Mode |
| Toolchain | Xcode와 Swift 버전 |
| OS | macOS와 iOS Simulator 또는 실제 기기 버전 |
| Hardware | Mac과 iPhone 또는 Simulator 모델 |
| Build | Debug 또는 Release, 최적화 설정 |
| Scenario | 관계 구조, Motion 수, Target 수, 충돌 위치 |
| Sampling | Warm-up 횟수, 측정 횟수, 대표값 산정 방식 |

다른 환경에서 나온 숫자를 하나의 표에서 직접 증감률로 계산하지 않습니다.

### Compiler Benchmark 입력

각 크기에서 다음 시나리오를 나눠 측정합니다.

| Motion | Target | 시나리오 |
| ---: | ---: | --- |
| 10 | 3 | 작은 실제 사용 형태 |
| 100 | 20 | Serial, Parallel, Stagger 혼합 |
| 1,000 | 100 | 깊은 중첩과 동일 Target 연속 Motion |
| 10,000 | 1,000 | 확장성 확인용 큰 입력 |

각 크기에서 다음 입력 변형을 만듭니다.

- 충돌 없음
- 첫 Target의 마지막 Motion에서 충돌
- 동일 Offset에 많은 Target이 시작
- 깊은 Serial 중첩
- 넓은 Parallel Group
- 일정 간격 Stagger

입력 생성 시간은 Compile 시간 측정에서 제외합니다.

### Compiler 계측

Wall-clock만으로 O(n)과 O(n²)을 판정하지 않습니다. 테스트 전용 Counter를 주입하거나 내부 계측 빌드에서 다음 횟수를 기록합니다.

- DSL Node 방문 수
- Motion Validation 수
- 정렬 입력 수
- 충돌 구간 비교 수
- Track 삽입 수
- Batch 삽입 수

Counter는 Release Runtime에 불필요한 분기를 만들지 않도록 테스트 전용 Generic, 내부 Hook 또는 조건부 계측으로 구현합니다.

### Compile 합격 기준

필수 기준은 다음과 같습니다.

- 충돌 검사 비교 수가 `n - t`를 넘지 않습니다.
- 정렬 외 단계의 방문 수가 입력 Motion 수에 선형으로 증가합니다.
- 입력이 10배가 됐을 때 충돌 검사 단계가 100배로 증가하는 형태를 보이지 않습니다.
- Golden Data와 공개 오류 결과가 Baseline과 같습니다.

절대 밀리초 기준은 같은 환경의 WBS-01 결과를 얻은 뒤 결과 표에 확정합니다. 기준을 정할 때 단일 최솟값이 아니라 Warm-up 후 반복 측정의 중앙값과 변동 폭을 사용합니다.

### Runtime 구조 계측

테스트용 Factory와 Probe로 다음 객체의 생성·종료 수를 기록합니다.

- Playback Session
- Scheduler Task
- Clock Wait
- Renderer Batch 호출
- Presentation Frame Waiter
- Target Lease
- Gate Waiter

필수 불변 조건은 다음과 같습니다.

```text
created scheduler tasks == started sessions
active scheduler tasks after finish == 0
active leases after finish == 0
active gate waiters after cancel == 0
frame waits in one presentation batch == 1
```

### Replay Stress Test

동일 Target과 다중 Target Timeline에서 Replay를 연속 100회 요청합니다.

검증 순서는 다음과 같습니다.

1. 이전 Session이 실행 중일 때 새 Replay를 요청합니다.
2. 일부 Replay는 첫 Batch 전, 일부는 중간 Batch 사이에 요청합니다.
3. Test Clock을 마지막 Deadline 이후까지 진행합니다.
4. 최신 Session의 최종값만 남는지 확인합니다.
5. Registry, Lease, Scheduler Task, Gate Waiter 수가 0인지 확인합니다.
6. weak Probe로 이전 Session과 Callback이 해제됐는지 확인합니다.

실제 SwiftUI 통합 Stress Test는 횟수를 줄여 실행할 수 있지만, Core Runtime Test는 Virtual Clock으로 100회를 모두 실행합니다.

### Cancel Stress Test

다음 Cancel 시점을 각각 검증합니다.

- Binding 전
- Prime 직후
- Presentation Frame 대기 중
- 첫 Batch 직전
- Batch 사이
- 마지막 Deadline 직전
- 이미 종료된 뒤

Cancel 후 현재값은 유지하며 이후 Renderer 호출은 없어야 합니다. Target 하나만 Cancel한 Timeline에서는 다른 Target Event가 계속 실행돼야 합니다.

### 같은 Batch 시작 편차

Core Test에서는 한 Renderer 호출에 같은 Batch가 전달되는지 확인합니다. 실제 SwiftUI 계측에서는 각 Store End Value 쓰기 직전의 단조 시각을 기록해 같은 Batch 안의 편차를 확인합니다.

수치는 측정 환경과 함께 기록합니다. 눈에 띄는 시차가 없더라도 Task 또는 `await` 경계가 Batch 내부에 발견되면 구조적 Gate 실패로 처리합니다.

### 상태 쓰기와 SwiftUI Update

Renderer Probe는 Target과 Motion별 상태 쓰기 수를 기록합니다.

- 첫 Motion: Prime 1회 + End 1회
- 이후 Motion: Start 1회 + End 1회
- Cancel된 Event: 0회
- Lease가 없는 Event: 0회

SwiftUI Instrument로 Demo의 Body Update 수를 기록합니다. Body Update가 Baseline보다 늘었다면 어떤 Store 쓰기가 원인인지 Renderer Probe와 대조합니다.

### 메모리와 해제

Unit Test의 weak Probe와 Instruments Allocations를 함께 사용합니다.

확인 대상은 다음과 같습니다.

- 화면을 닫은 뒤 Target Store
- 종료 뒤 Playback Session
- 취소 뒤 Scheduler Task와 Clock Continuation
- Frame 뒤 DisplayLink와 Gate Waiter
- Replay 뒤 이전 Session Closure

단위 테스트는 객체 해제를 결정론적으로 확인하고, Instruments는 실제 Demo 경로에서 반복 증가가 없는지 확인합니다.

### 시각 회귀 매트릭스

| 화면 | 동작 | 확인 항목 |
| --- | --- | --- |
| Timeline Preview · Serial | 첫 진입, Replay | 제목, 카드, 항목이 선언 순서대로 시작합니다. |
| Timeline Preview · Parallel | 첫 진입, Replay | Delay를 유지하며 겹쳐 시작합니다. |
| Success Timeline · Serial | 첫 진입, Replay | 원, 텍스트, 상세, 버튼의 순차 흐름이 같습니다. |
| Success Timeline · Parallel | 첫 진입, Replay | 겹치는 시간표와 최종 상태가 같습니다. |

모든 화면에서 다음 회귀를 확인합니다.

- 완성 상태가 먼저 보였다가 사라짐
- 제목 또는 텍스트가 흐릿하게 이동함
- Scale 중 Shape가 잘림
- Target마다 시작 시차가 보임
- Replay가 첫 진입과 다른 순서를 보임
- 빠른 Replay 뒤 이전 Animation이 되살아남

### V2 기본 전환 판정

다음 조건을 모두 만족하면 Runtime 기본 Feature Switch를 V2로 바꿉니다.

1. WBS-01 계약과 Golden Data가 모두 통과합니다.
2. 구조적 성능 Gate가 모두 통과합니다.
3. 같은 환경의 Compile 시간과 UI 계측에서 설명되지 않는 중대한 회귀가 없습니다.
4. Demo 시각 회귀 매트릭스를 모두 확인합니다.
5. Replay와 Cancel Stress Test 뒤 잔존 객체가 없습니다.
6. Legacy로 즉시 되돌릴 Switch가 WBS-08 전까지 유지됩니다.

## 예상 파일 변경

### 추가

- `Tests/PulseTests/PlaybackPlanBenchmarkTests.swift` 또는 별도 Benchmark Target
- `Tests/PulseTests/RuntimeInstrumentationTests.swift`
- `Tests/PulseTests/RuntimeStressTests.swift`
- `Tests/PulseTests/RuntimeMemoryTests.swift`
- 필요하면 `docs/core-runtime-wbs/evidence/` 아래 측정 결과 문서

### 수정

- Compiler, Scheduler, Registry, Gate의 테스트용 계측 지점
- Runtime Feature Switch 기본값
- Demo Scheme 또는 Runtime 선택 구성
- 이 문서의 확정 성능 기준과 측정 결과 링크

### 삭제

없습니다.

## 구현 체크리스트

- [x] Benchmark 입력 생성기를 구현합니다.
- [x] Compiler 단계별 연산 Counter를 구현합니다.
- [x] Session, Task, Frame Waiter, Lease Probe를 구현합니다.
- [x] Replay 100회 Stress Test를 구현합니다.
- [x] Cancel 시점별 Stress Test를 구현합니다.
- [x] 상태 쓰기 횟수와 Batch 시작 편차를 계측합니다.
- [x] weak Probe 기반 해제 테스트를 추가합니다.
- [x] Instruments 측정 절차와 Simulator 지원 범위를 기록합니다.
- [x] Demo 네 화면을 Baseline과 같은 조건으로 촬영합니다.
- [x] 측정 결과를 근거로 V2 기본 전환 여부를 판정합니다.

## 검증 체크리스트

- [x] 충돌 비교 횟수가 `n - t` 이하입니다.
- [x] 정렬 외 Compiler 단계가 선형 방문 수를 가집니다.
- [x] Session당 Scheduler Task가 정확히 하나입니다.
- [x] 한 표시 Batch가 Frame Waiter 하나를 사용합니다.
- [x] 종료 뒤 Registry Session과 Lease가 0개입니다.
- [x] Cancel 뒤 상태 쓰기가 발생하지 않습니다.
- [x] Replay 100회 뒤 최신 최종값만 남습니다.
- [x] 화면 종료 뒤 Target Store와 Session이 해제됩니다.
- [x] Demo 네 화면에서 필수 시각 회귀가 없습니다.
- [x] 결과 표에 환경, 커밋, 반복 방식이 기록됩니다.

## 완료 조건

- 구조적 성능 목표를 자동 테스트로 확인할 수 있습니다.
- 같은 환경에서 Legacy와 V2 실행 비용을 비교한 근거가 남습니다.
- Runtime V2가 기존 공개 계약과 Demo 시각 동작을 유지합니다.
- Replay, Cancel, 화면 종료 뒤 Task와 객체가 남지 않습니다.
- V2 기본 전환 여부가 `Ready` 또는 `Revise`로 명확히 판정됩니다.

`Revise` 판정이면 WBS-08로 넘어가지 않습니다. 원인이 속한 WBS-02부터 WBS-06 중 하나로 돌아가 수정하고 전체 WBS-07을 다시 실행합니다.

## 검증 결과

판정은 **Ready**입니다. Runtime V2를 기본 경로로 전환하고 WBS-08 전까지 Legacy 롤백 Switch를 유지합니다.

측정 환경, 자동 계측 결과, Release Benchmark, Demo 영상과 Instruments 지원 범위는 [WBS-07 검증 결과](evidence/wbs-07-performance-and-regression.md)에 기록했습니다.

## 롤백

V2를 기본값으로 바꾼 뒤 회귀가 발견되면 Feature Switch를 Legacy로 되돌립니다. 성능 최적화 PR은 Runtime 연결 PR과 분리해 개별 되돌림이 가능해야 합니다. 최적화 때문에 계약 또는 시각 결과가 바뀌면 최적화를 제거하고 정확한 V2 구현을 유지합니다.

## 미결정 사항

- 절대 Compile 시간은 고정 임곗값 대신 동일 환경의 중앙값과 구조 Counter를 함께 사용합니다. 같은 Batch 쓰기는 60Hz Frame Budget인 16ms 안에서 끝나야 합니다.
- Benchmark는 CI Runner 변동 폭 때문에 필수 Check로 두지 않습니다. 구조 Counter Test는 일반 테스트에 포함합니다.
- 영상과 Trace 원본은 저장소에 보관하지 않습니다. 실제 기기 Instruments 결과가 필요한 Release 검증에서는 CI Artifact 또는 PR 첨부를 사용합니다.
