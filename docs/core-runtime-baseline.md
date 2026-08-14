---
title: Pulse Core Runtime Baseline
description: WBS-01에서 고정한 공개 계약, Legacy Runtime 구조, Schedule 성능과 Demo 시각 검증 조건을 기록합니다.
---

# Pulse Core Runtime Baseline

## 문서의 목적

이 문서는 WBS-01에서 측정한 Legacy Runtime의 기준값과 재현 방법을 기록합니다. 이후 Runtime V2 결과는 같은 환경과 입력으로 측정하고, 수치 차이와 사용자에게 보이는 동작 차이를 이 문서와 비교합니다.

Baseline은 합격 기준이 아닙니다. 현재 구현을 바꾸기 전의 비교 기준이며, 절대 허용치는 WBS-07에서 정합니다.

## 기준 소스

| 항목 | 값 |
| --- | --- |
| 기준 브랜치 | `feat/#3` |
| Legacy 기준 커밋 | `17d6971` |
| 관련 Issue | `#3` |
| 설계 | `docs/core-runtime-redesign-plan.md` |
| Work Package | `docs/core-runtime-wbs/01-contract-and-baseline.md` |

WBS-01 변경은 테스트, Benchmark Target과 내부 Runtime 선택 지점만 추가합니다. Feature Switch의 기본값은 `legacy`이므로 아래 재생 결과는 기존 실행 경로를 사용합니다.

## 측정 환경

| 항목 | 값 |
| --- | --- |
| macOS | 26.5.2 (Build 25F84) |
| Xcode | 26.4 (Build 17E192) |
| Swift | Apple Swift 6.3 |
| Host Architecture | Apple Silicon, `arm64` |
| Package Platform | `arm64e-apple-macos14.0` |
| Simulator | iPhone 16 Pro Max, iOS 26.0 |
| Schedule Benchmark | SwiftPM Release, 5회 실행의 중앙값 |
| Demo Build | Xcode Release, iOS Simulator |

## 자동 계약 Baseline

WBS-01 시작 전에는 7개 Suite의 45개 테스트가 통과했습니다. WBS-01에서는 다음 계약을 별도 Suite로 분리해 전체 10개 Suite, 56개 테스트로 고정했습니다.

| Suite | 고정하는 계약 |
| --- | --- |
| `PublicDSLCompileTests` | 내부 심볼 없이 컴파일되는 공개 DSL |
| `RuntimeContractTests` | Pulse·Timeline Golden Data, 오류 인덱스, Runtime 선택, Cancel과 Target 해제 |
| `RuntimeBaselineTests` | Legacy Target별 Task, 숨겨진 Target 준비, Replay 100회 뒤 소유권 |

실행 명령은 다음과 같습니다.

```bash
swift test
```

## Schedule 성능 Baseline

`PulseRuntimeBaseline`은 모든 Motion이 동시에 시작하는 Timeline을 만듭니다. `no-conflict`는 모든 TargetID가 다르고, `conflict-at-end`는 마지막 두 Motion만 같은 TargetID를 사용합니다. 후자는 기존 충돌 검사가 거의 모든 쌍을 확인한 뒤 오류를 찾는 입력입니다.

```bash
swift run -c release PulseRuntimeBaseline
```

2026년 8월 14일에 5회 실행한 중앙값은 다음과 같습니다.

| 시나리오 | Motion 10개 | Motion 100개 | Motion 1,000개 | Motion 10,000개 |
| --- | ---: | ---: | ---: | ---: |
| 충돌 없음 | 0.006ms | 0.041ms | 1.339ms | 104.903ms |
| 마지막 충돌 | 0.004ms | 0.040ms | 1.347ms | 102.597ms |

절대 시간은 실행 환경에 따라 달라집니다. WBS-07에서는 같은 명령과 Host에서 Runtime V2를 측정하고, 입력 크기가 커질 때의 증가율을 함께 비교합니다.

## Legacy 재생 구조 Baseline

`RuntimeBaselineTests`가 기록한 Legacy Runtime의 재생 구조는 다음과 같습니다.

| 시나리오 | 현재 결과 |
| --- | --- |
| 준비된 Target 4개 재생 | 활성 Playback 4개, Task 4개 |
| 숨겨진 Target 4개 대기 | 활성 Playback 4개, Task 0개 |
| 마지막 숨겨진 Target 준비 | Target Task 4개를 시작 |
| 같은 Target Replay 100회 | 최신 Playback 1개, Task 1개만 유지 |
| Cancel 이후 | 활성 Playback 0개, Task 0개 |

이 값은 새 Runtime의 목표가 아닙니다. WBS-03의 Session당 단일 Task와 WBS-05의 공유 Presentation Gate를 비교할 Legacy 기준입니다.

## Demo 시각 Baseline

시각 비교 대상은 다음 네 화면입니다.

| 화면 | 재생 방식 | 확인할 내용 |
| --- | --- | --- |
| Timeline Preview | Serial | 첫 진입, 첫 재생 완료, Replay, 재생 중 Replay, 재진입 |
| Timeline Preview · Parallel | Parallel + Delay | 같은 Target의 시작 시차와 겹치는 재생 |
| Success Timeline | Serial | 숨겨진 Target의 첫 Frame과 단계별 표시 |
| Success Timeline · Parallel | Parallel + Delay | 겹치는 표시와 Replay 뒤 최종 상태 |

2026년 8월 14일에 iPhone 16 Pro Max, iOS 26.0, Release 앱에서 네 화면을 각각 녹화했습니다. 각 영상에는 첫 진입, Replay 두 번, 재생 중 Replay와 재진입이 포함됩니다.

| 화면 | 영상 이름 | 확인 결과 |
| --- | --- | --- |
| Timeline Preview | `pulse-wbs01-timeline-serial.mp4` | 첫 진입과 Replay가 같은 순서로 끝남 |
| Timeline Preview · Parallel | `pulse-wbs01-timeline-parallel.mp4` | Delay를 포함한 겹치는 재생과 Replay가 끝값에 도달함 |
| Success Timeline | `pulse-wbs01-success-serial.mp4` | 첫 Frame에서 완성 상태가 먼저 보이지 않고 순차 재생됨 |
| Success Timeline · Parallel | `pulse-wbs01-success-parallel.mp4` | 겹치는 재생과 재생 중 Replay가 최신 요청으로 끝남 |

Demo는 다음 명령으로 Release 빌드를 확인했습니다.

```bash
xcodebuild \
  -project Demo/PulseDemo/PulseDemo.xcodeproj \
  -scheme PulseDemo \
  -configuration Release \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro Max,OS=26.0' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

영상은 저장소에 커밋하지 않습니다. 파일 이름과 수동 검증 결과는 구현 PR의 Testing 섹션에 남깁니다. WBS-07에서도 같은 순서로 촬영해 비교합니다.

## 비교 규칙

- Runtime V2도 같은 공개 DSL Fixture를 컴파일해야 합니다.
- Golden Data의 시간은 `0.000001`초 허용 오차 안에서 같아야 합니다.
- Schedule 성능은 같은 Host, Release 구성, 입력 크기와 실행 횟수로 측정합니다.
- Replay와 Cancel은 최종값만 보지 않고 이전 예약이 뒤늦게 값을 덮는지도 확인합니다.
- Demo는 첫 진입과 Replay를 분리해 관찰합니다.
- 수치나 시각 결과가 달라지면 최적화로 간주하기 전에 계약 변경 여부를 먼저 기록합니다.

## WBS-07 비교 결과

2026년 8월 15일에 같은 Mac과 Toolchain에서 Runtime V2를 다시 측정했습니다. WBS-01과 같은 모양의 10,000개 입력에서 충돌 없음은 104.903ms에서 8.111ms로, 마지막 충돌은 102.597ms에서 4.594ms로 줄었습니다. 구조 Counter는 충돌 비교가 Motion `n`과 활성 Target `t`에 대해 `n - t`번임을 확인합니다.

21개 Suite의 125개 테스트와 Release Demo 네 화면의 첫 진입·Replay 검증을 통과해 Runtime V2를 기본 경로로 전환했습니다. 전체 환경, 입력 매트릭스와 제한 사항은 [WBS-07 검증 결과](core-runtime-wbs/evidence/wbs-07-performance-and-regression.md)에서 확인합니다.
