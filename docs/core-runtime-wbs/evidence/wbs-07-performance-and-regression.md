---
title: WBS-07 Performance와 Regression 검증 결과
description: Runtime V2의 구조 계측, Release Benchmark, 수명주기 검증과 Demo 시각 회귀 결과를 기록합니다.
---

# WBS-07 Performance와 Regression 검증 결과

## 판정

**Ready**

Runtime V2는 공개 DSL과 Golden Data를 유지하면서 구조적 성능 Gate, Replay·Cancel 수명주기, Release Benchmark와 Demo 시각 회귀 검증을 통과했습니다. 패키지 기본 Runtime을 V2로 전환합니다. WBS-08에서 Legacy Runtime을 제거하기 전까지 `-PulseRuntimeLegacy` 또는 `PULSE_RUNTIME=legacy`로 즉시 되돌릴 수 있습니다.

## 측정 환경

| 항목 | 값 |
| --- | --- |
| 측정일 | 2026-08-15 |
| Source | `codex/feat/#15`, `48c6652` 기반 작업 트리 |
| macOS | 26.5.2 (25F84) |
| Mac | MacBook Pro (Mac16,7), Apple M4 Pro, 48GB |
| Xcode | 26.4 (17E192) |
| Swift | 6.3 |
| Host Architecture | `arm64` |
| Simulator | iPhone 16 Pro Max, iOS 26.0, 60Hz |
| Benchmark | SwiftPM Release, warm-up 1회 뒤 5회 측정의 중앙값 |
| Demo | Xcode Release, Code Signing 비활성화 |

## 자동 검증

`swift test`에서 21개 Suite의 125개 테스트가 통과했습니다.

| Gate | 결과 | 근거 |
| --- | --- | --- |
| 충돌 비교 횟수 | 통과 | Motion `n`, 활성 Target `t`에 대해 정확히 `n - t`회 |
| Compiler 정렬 외 단계 | 통과 | Node 방문, 검증, Track·Batch 삽입 횟수가 Motion 수에 선형 증가 |
| Scheduler Task | 통과 | Motion 10,000개와 Target 1,000개에서도 Session당 1개 |
| Presentation Frame 대기 | 통과 | 같은 표시 Batch에서 1개 공유 |
| Renderer 쓰기 | 통과 | 첫 Motion은 Prime·End, 후속 Motion은 Start·End만 기록 |
| 같은 Batch 시작 | 통과 | Target 20개의 쓰기가 선언 순서대로 한 MainActor 구간에서 16ms 이내 완료 |
| Replay | 통과 | 100회 연속 Replay 뒤 최신 Session의 최종값만 유지 |
| Cancel | 통과 | Cancel 뒤 Renderer 쓰기 증가 없음, 반복 Cancel은 멱등적 |
| 수명주기 | 통과 | 종료·대기 취소 뒤 Session, Lease, Scheduler Task, Gate Waiter가 0개 |
| 메모리 | 통과 | weak Probe로 Session과 Presentation Waiter 해제 확인 |

구조 계측은 테스트에서만 사용하는 내부 Hook과 Counter로 수집합니다. 기본 Compiler 경로는 비활성 계측 전략으로 컴파일되므로 Release 실행 경로에 Counter 저장을 추가하지 않습니다.

## Release Compiler Benchmark

다음 표는 WBS-01과 동일한 입력 모양을 현재 Runtime V2 Compiler로 측정한 값입니다.

| 시나리오 | Motion 10개 | Motion 100개 | Motion 1,000개 | Motion 10,000개 |
| --- | ---: | ---: | ---: | ---: |
| 충돌 없음 | 0.013ms | 0.073ms | 0.725ms | 8.111ms |
| 마지막 충돌 | 0.005ms | 0.045ms | 0.421ms | 4.594ms |

같은 Host에서 기록한 WBS-01 Legacy 10,000개 결과는 충돌 없음 104.903ms, 마지막 충돌 102.597ms였습니다. Runtime V2는 각각 약 12.9배, 22.3배 빠릅니다. 작은 입력에서는 절대 차이가 0.1ms보다 작으므로 배수보다 확장성 곡선을 판단 근거로 사용합니다.

추가 입력 매트릭스의 중앙값은 다음과 같습니다.

| 시나리오 | Motion 10개 | Motion 100개 | Motion 1,000개 | Motion 10,000개 |
| --- | ---: | ---: | ---: | ---: |
| 충돌 없음 | 0.009ms | 0.070ms | 0.642ms | 6.629ms |
| 마지막 충돌 | 0.005ms | 0.038ms | 0.363ms | 3.660ms |
| 깊은 Serial | 0.020ms | 0.115ms | 1.062ms | 10.771ms |
| 넓은 Parallel | 0.010ms | 0.087ms | 1.044ms | 9.800ms |
| Stagger | 0.009ms | 0.091ms | 1.083ms | 9.615ms |
| 동일 Offset | 0.010ms | 0.070ms | 0.644ms | 6.916ms |

Benchmark는 입력 생성 시간을 제외하고 Compiler 호출만 측정합니다. CSV 전체 결과는 다음 명령으로 다시 만들 수 있습니다.

```bash
swift run -c release PulseRuntimeBaseline
```

## Demo 시각 회귀

다음 네 화면을 Release 앱에서 각각 열고 Replay를 실행해 촬영했습니다.

| 화면 | 영상 이름 | 결과 |
| --- | --- | --- |
| Timeline Preview · Serial | `pulse-wbs07-timeline-serial.mp4` | 제목, 카드, 항목이 순서대로 나타나고 Replay 결과가 첫 진입과 같음 |
| Timeline Preview · Parallel | `pulse-wbs07-timeline-parallel.mp4` | Delay를 유지한 겹치는 재생과 최종 상태가 정상 |
| Success Timeline · Serial | `pulse-wbs07-success-serial.mp4` | 원, 텍스트, 상세, 버튼의 순차 흐름과 원의 경계가 정상 |
| Success Timeline · Parallel | `pulse-wbs07-success-parallel.mp4` | 겹치는 시간표와 Replay 뒤 최종 상태가 정상 |

완성 상태가 먼저 보이는 깜빡임, 제목 흐림, Shape 잘림, Target별 가시적인 시작 시차, 이전 Replay의 재등장은 확인되지 않았습니다. 영상과 Trace 원본은 저장소 크기를 늘리지 않도록 커밋하지 않습니다.

## Instruments 확인 범위

동일 Simulator에 `xctrace`로 `Animation Hitches`, `SwiftUI`, `Allocations`를 attach했습니다. Xcode 26.4의 iOS Simulator는 앞의 두 Instrument를 지원하지 않았고, Allocations 기록도 정상적으로 종료·내보내기되지 않았습니다. 따라서 지원되지 않는 Trace에서 수치를 만들지 않았습니다.

이번 판정은 다음 결정론적 대체 근거를 사용합니다.

- Renderer write phase와 단조 시각 Probe
- Session, Task, Lease, Gate Waiter 활성 수 Counter
- 종료와 취소 뒤 weak 참조 해제 테스트
- Release Simulator의 네 화면 영상 비교

실제 기기 Instruments 기록은 WBS-09 Release 준비에서 다시 실행합니다. 이는 이번 구조적 Gate와 Simulator 시각 회귀를 무효화하지 않지만, 기기별 절대 Hitch나 Allocation 보장을 의미하지 않습니다.

## 실행 명령

```bash
swift test
swift run -c release PulseRuntimeBaseline
xcodebuild \
  -project Demo/PulseDemo/PulseDemo.xcodeproj \
  -scheme PulseDemo \
  -configuration Release \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro Max,OS=26.0' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

## 남은 범위

- Benchmark는 CI Runner 편차가 크므로 현재 필수 Check로 만들지 않습니다. 구조 Counter Test는 일반 테스트에 포함합니다.
- Plan Cache, Background Compile, 전역 Scheduler는 현재 결과로 필요성이 확인되지 않아 도입하지 않습니다.
- WBS-08은 Legacy Runtime과 임시 선택 경로를 제거합니다. 제거 전까지 Legacy 롤백 Switch를 유지합니다.
