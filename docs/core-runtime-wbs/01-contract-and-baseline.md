---
title: WBS-01 Contract와 Baseline
description: Pulse Core Runtime을 교체하기 전에 공개 DSL, 시간표, 재생 동작과 성능 기준을 고정합니다.
---

# WBS-01 Contract와 Baseline

## 요약

새 Runtime을 구현하기 전에 현재 사용자가 의존하는 계약과 Legacy Runtime의 동작을 자동 검증 가능한 기준으로 고정합니다. 이후 Work Package는 이 기준을 통과해야 하며, 차이가 생기면 의도된 변경인지 회귀인지 먼저 판정합니다.

## 구현 결과

이 Work Package가 끝나면 다음 결과를 얻습니다.

- README와 Demo에서 사용하는 공개 DSL 문법을 컴파일로 검증합니다.
- Pulse와 Timeline Schedule의 대표 결과를 Golden Data로 비교합니다.
- Replay, Cancel, Target 해제, 최초 표시의 현재 동작을 Characterization Test로 고정합니다.
- Compiler와 재생 경로의 초기 성능과 Task 구조를 기록합니다.
- 새 Runtime을 병렬로 연결할 내부 Feature Switch를 추가하되 기본값은 Legacy로 유지합니다.

## 선행 작업

없습니다.

## 설계서 참조

- [공개 DSL 보존 계약](../core-runtime-redesign-plan.md#공개-dsl-보존-계약)
- [현재 런타임 진단](../core-runtime-redesign-plan.md#현재-런타임-진단)
- [테스트 전략](../core-runtime-redesign-plan.md#테스트-전략)
- [롤백 전략](../core-runtime-redesign-plan.md#롤백-전략)
- [WBS-01 Baseline Evidence](../core-runtime-baseline.md)

## 현재 구현과 근거

현재 `swift test`는 7개 Suite의 45개 테스트를 통과합니다. 이 수치는 구현이 진행되며 늘어날 수 있으므로 테스트 개수 자체를 완료 조건으로 사용하지 않습니다. 아래 계약이 계속 검증되는지를 기준으로 삼습니다.

| 현재 위치 | 고정할 계약 |
| --- | --- |
| `Sources/Pulse/Easing/Easing.swift` | Easing Token과 Spring 기본 재생 시간 |
| `Sources/Pulse/Motion/Motion.swift` | Property, Easing, Duration, Delay 값 의미 |
| `Sources/Pulse/Pulse.swift` | Target과 Motion 선언 순서, 직접 재생 가능 여부 |
| `Sources/Pulse/PulseSchedule.swift` | Motion 검증, Delay와 Duration을 반영한 순차 시간표 |
| `Sources/Pulse/Timeline.swift` | Serial, Parallel, Stagger 관계와 중첩 문법 |
| `Sources/Pulse/TimelineSchedule.swift` | 절대 시작 시각, 선언 순서, 충돌 오류 의미 |
| `Sources/Pulse/SwiftUI/PulseTarget.swift` | 두 Target 선언 방식, 초기 표시, Cancel과 isPlaying |
| `Sources/Pulse/SwiftUI/Timeline+SwiftUI.swift` | Binding 누락·해제·중복 ID 거절 |
| `Sources/Pulse/SwiftUI/MotionPlaybackSession.swift` | Replay가 이전 예약을 무효화하고 현재 값을 유지하는 Cancel |

Demo의 비교 기준은 다음 네 화면입니다.

- `TimelinePreviewView`의 Serial 재생
- `TimelinePreviewView`의 Parallel + Delay 재생
- `SuccessTimelineView`의 Serial 재생
- `SuccessTimelineView`의 Parallel + Delay 재생

## 범위

- 공개 DSL Compile Fixture
- Pulse와 Timeline Schedule Golden Data
- 재생과 생명주기 Characterization Test
- Legacy Compiler와 Runtime Baseline
- 내부 Runtime Feature Switch
- Baseline 기록 방법과 비교 절차

## 범위 밖

- Compiler 알고리즘 변경
- Target Store와 Session 소유권 변경
- 최초 표시 대기 로직 변경
- Legacy Runtime 파일 삭제
- 새로운 공개 API 또는 DSL 추가
- 성능 임계값을 근거 없이 확정하는 작업

## 기술 설계

### 공개 DSL Compile Fixture

`Tests/PulseTests/PublicDSLCompileTests.swift`는 `@testable import` 없이 `Pulse`를 가져옵니다. 테스트가 내부 심볼에 기대지 않게 만들어 실제 사용자가 컴파일할 수 있는 문법만 검증합니다.

Fixture는 다음 선언을 각각 포함합니다.

1. `@PulseTarget` 기본 선언
2. `@PulseTarget(.hidden)` 선언
3. `PulseTarget(id:)` 직접 생성
4. `Pulse(target:) { Motion(...) }.play()`
5. `Timeline { serial { parallel { stagger { ... } } } }.play()`
6. `AnimateTransition`을 Motion Builder에서 사용하는 선언
7. `PulsePlayer.play(_:on:)`의 throwing API
8. `.pulseTarget(_:)`으로 View와 Target을 연결하는 선언

Fixture는 동작을 검증하기보다 Source Compatibility를 검증합니다. Runtime 동작은 기존 Unit Test와 Characterization Test가 맡습니다.

### 계약 매트릭스

새 `Tests/PulseTests/RuntimeContractTests.swift`는 계약을 다음 범주로 묶습니다.

| 범주 | 반드시 유지할 결과 |
| --- | --- |
| Motion 검증 | 빈 Property, 중복 Kind, 비유한 값, 잘못된 Delay와 Duration을 거절합니다. |
| Duration | Bezier는 명시 Duration을 사용하고 Spring은 명시값 또는 Token 기본값을 사용합니다. |
| Pulse 순서 | 각 Motion의 Delay가 앞 Motion 종료 뒤 적용됩니다. |
| Timeline 관계 | Serial, Parallel, Stagger와 중첩 결과가 현재 절대 시간표와 같습니다. |
| 충돌 | 같은 Target의 겹치는 실제 Motion 구간을 거절하고 맞닿은 구간을 허용합니다. |
| Binding | 누락, 해제, 같은 ID의 서로 다른 Store를 부분 재생 없이 거절합니다. |
| Replay | 이전 예약이 새 재생의 값을 덮어쓰지 않습니다. |
| Cancel | 이후 Motion을 실행하지 않고 현재 `MotionValues`를 유지합니다. |

### Schedule Golden Data

Golden Data는 직렬화 파일을 새로 도입하지 않습니다. `Codable`을 공개 모델에 추가할 이유가 없기 때문입니다. 테스트 안에 다음 값 배열을 명시하고 결과를 비교합니다.

- `TargetID`
- `startTime`
- `duration`
- `endTime`
- `declarationIndex`
- 전체 `totalDuration`
- 예상 오류와 오류에 포함된 선언 인덱스

부동소수점 시간은 기존 테스트처럼 허용 오차를 두고 비교합니다. 새 Compiler가 `Duration`을 사용하더라도 공개 Facade의 `TimeInterval` 결과는 같은 허용 오차 안에서 일치해야 합니다.

### Runtime Characterization

Legacy Runtime의 내부 구현이 아니라 사용자에게 보이는 결과를 기록합니다.

- 첫 Motion 시작값이 Animation 없이 적용됩니다.
- 같은 Target을 다시 재생하면 이전 예약이 실행되지 않습니다.
- Target 하나를 취소하면 해당 Target의 이후 Motion만 멈춥니다.
- Timeline의 다른 Target은 계속 실행됩니다.
- Target이 해제되면 Crash 없이 남은 Event를 건너뜁니다.
- `.hidden` Target은 준비 신호 전까지 재생하지 않습니다.
- 모든 숨겨진 Target이 준비된 뒤 Timeline이 공통 시점에서 시작합니다.

실제 시간을 기다리는 기존 테스트는 Baseline 용도로 유지합니다. WBS-03에서 Virtual Clock 테스트를 추가한 뒤에도 사용자 관점 통합 테스트로 남깁니다.

### 시각 Baseline

Demo 영상은 같은 Simulator, 화면 크기, Debug 또는 Release 구성, 녹화 프레임률을 사용합니다. 각 영상에는 다음 구간을 포함합니다.

1. 목록에서 상세 화면으로 첫 진입
2. 첫 재생 종료까지의 화면
3. Replay 두 번
4. 재생 중 Replay 한 번
5. 뒤로 이동한 뒤 같은 화면 재진입

Binary 영상을 저장소에 바로 추가하지 않습니다. PR 또는 Issue 첨부 위치와 촬영 환경을 Baseline 기록에 남기고, WBS-07에서 같은 조건으로 다시 촬영합니다.

### 성능 Baseline

Baseline은 합격 기준이 아니라 비교 기준입니다. Release 구성에서 다음 항목을 여러 번 측정하고 중앙값 또는 대표값과 측정 환경을 함께 기록합니다.

- 10, 100, 1,000, 10,000 Motion Timeline Schedule 생성 시간
- 동일 Target 충돌이 없는 경우와 마지막에 충돌하는 경우의 검사 시간
- Timeline 재생 한 번에 생성되는 Task 수
- 숨겨진 Target 수에 따른 표시 준비 작업 수
- Replay 100회 뒤 살아 있는 Session과 Task 수
- Demo 첫 진입 Animation Hitch와 SwiftUI Body Update 수

절대 허용 시간은 이 측정 결과와 WBS-07의 새 Runtime 결과를 비교한 뒤 정합니다.

### 내부 Feature Switch

Feature Switch는 공개 API로 노출하지 않습니다. 내부 재생 진입점이 `legacy`와 `runtimeV2` 중 하나를 선택하게 만들고 기본값은 `legacy`로 둡니다.

Switch는 다음 원칙을 지킵니다.

- 공개 DSL 값에 Runtime 선택 상태를 저장하지 않습니다.
- 테스트는 Runtime을 명시적으로 선택하고 종료 후 기본값을 복원합니다.
- 하나의 재생 요청 안에서 Legacy와 V2를 섞지 않습니다.
- V2가 실패했다고 같은 요청을 Legacy로 자동 재실행하지 않습니다.
- WBS-08에서 Switch와 Legacy 분기를 함께 제거할 수 있게 한 파일에 진입 결정을 모읍니다.

### Baseline 결과 기록

측정값과 환경은 이 Work Package의 구현 PR 본문 또는 별도 Evidence 문서에 기록합니다. 다음 정보가 없으면 성능 수치를 비교 근거로 사용하지 않습니다.

- 커밋과 브랜치
- macOS, Xcode, Swift 버전
- 기기 또는 Simulator 종류
- Debug 또는 Release 구성
- 실행 횟수와 대표값 선택 방식
- 측정한 시나리오와 입력 크기

## 예상 파일 변경

### 추가

- `Tests/PulseTests/PublicDSLCompileTests.swift`
- `Tests/PulseTests/RuntimeContractTests.swift`
- `Tests/PulseTests/RuntimeBaselineTests.swift` 또는 별도 Benchmark Target
- `Sources/Pulse/Runtime/PlaybackRuntimeMode.swift`

### 수정

- `Package.swift`: 별도 Benchmark Target이 필요하다고 결정한 경우에만 수정합니다.
- `Pulse.play()`와 `Timeline.play()`의 내부 진입점: Switch를 읽는 최소 분기만 추가합니다.
- 기존 Schedule과 Playback 테스트: Golden Data와 Characterization 항목을 보강합니다.

### 삭제

없습니다.

## 구현 체크리스트

- [x] 공개 DSL 목록과 실제 README·Demo 사용 코드를 대조합니다.
- [x] `@testable import`를 사용하지 않는 Compile Fixture를 추가합니다.
- [x] Pulse Schedule Golden Data를 추가합니다.
- [x] Serial, Parallel, Stagger, 깊은 중첩 Golden Data를 추가합니다.
- [x] 충돌 오류와 선언 순서 Golden Data를 추가합니다.
- [x] Replay, Cancel, Target 해제 Characterization Test를 추가합니다.
- [x] `.hidden` Target의 준비 전후 Characterization Test를 추가합니다.
- [x] Legacy 기본값을 유지하는 내부 Feature Switch를 추가합니다.
- [x] 성능과 시각 Baseline의 실행 환경을 기록합니다.

## 검증 체크리스트

- [x] `swift test`가 통과합니다.
- [x] Compile Fixture가 내부 심볼 없이 컴파일됩니다.
- [x] Runtime Switch가 `legacy`일 때 기존 45개 테스트의 의미가 유지됩니다.
- [x] Golden Data가 현재 Schedule 결과와 일치합니다.
- [x] Feature Switch를 바꿔도 공개 DSL 코드가 달라지지 않습니다.
- [x] Demo 네 화면의 첫 진입과 Replay 영상을 기록합니다.
- [x] 10개부터 10,000개 Motion까지 초기 Compile 시간을 기록합니다.

## 완료 조건

- 공개 DSL과 Schedule 결과를 자동으로 비교할 수 있습니다.
- Legacy Runtime의 Replay, Cancel, Target 생명주기, 최초 표시 동작이 테스트로 고정됩니다.
- 새 Runtime 구현 중 회귀를 판정할 Baseline 근거가 남습니다.
- Runtime V2를 선택할 수 있지만 기본 실행 경로는 Legacy입니다.
- 이 Work Package를 되돌려도 기존 Runtime 코드와 사용자 API는 영향을 받지 않습니다.

## 롤백

Feature Switch 진입점과 새 테스트만 추가하므로 롤백은 이 Work Package의 변경을 되돌리는 것으로 끝납니다. Baseline 테스트가 기존 동작을 잘못 고정했다고 확인되면 테스트를 먼저 수정하고, 이유를 PR과 이 문서의 미결정 사항에 기록합니다.

## 미결정 사항

- Benchmark는 기본 테스트 실행 시간을 늘리지 않도록 별도 `PulseRuntimeBaseline` Executable Target으로 관리합니다.
- WBS-01 영상은 저장소에 넣지 않고 PR 검증 기록으로 관리합니다. 장기 보관 방식은 WBS-07의 반복 측정 환경을 정할 때 확정합니다.
- 절대 성능 허용치는 WBS-01 측정값과 WBS-07 비교 결과가 나오기 전까지 확정하지 않습니다.
