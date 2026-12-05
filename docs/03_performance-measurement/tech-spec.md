# Pulse 성능 측정과 개선

- 프로젝트: Pulse (Swift Package · iOS 17 · macOS 14 · Swift 6)
- 브랜치: `perf/measurement` (main `c845417`에서 땀)
- 상태: 닫음 (2026-12-06). 1 · 3단계 끝, 2 · 4단계는 60Hz 앱 안 지표까지 하고 남은 항목은 안 함, 5 · 6 · 7단계는 `docs/04_release-0-4-0`으로 옮김(D-13) (`e93e5e9`)
- 작성일: 2026-12-05
- 출처: 사용자 요청(2026-12-05) "승인 계획해", 승인한 추천 "성능: 고칠 곳보다 재 볼 곳이 먼저예요 … 목록 50줄에 stagger를 걸었을 때 프레임 드롭이 있는지 Instruments로 재요 … 30Hz 화면에서 시작이 늦어지는지 … 재 보고 문제가 보이면 그때 개선을 기획하는 순서가 맞아요"
- 같은 내용: `tech-spec.html`, https://claude.ai/artifact/VDXXYDUErCfHsgEN91uWiQ

아직 재지 않은 두 가지를 기기 i(iPhone 15 Pro Max, iOS 26.3)에서 반복할 수 있는 방법으로 재요. 하나는 Target이 많을 때 프레임마다 드는 비용이고, 다른 하나는 화면이 30Hz로 그려질 때 원점이 250ms 상한까지 늦어지는지예요. 개선은 측정 결과로 판정한 뒤에만 해요.

## 한눈에 보기: 재지 않은 것 · 측정 방법 · 의심 구조 · 경계

main `c845417` 기준이에요.

### ① 재지 않은 것: Target 50개의 프레임 비용과 30Hz 원점 지연을 실기기에서 잰 적이 없어요

![① 재지 않은 것: Target 50개의 프레임 비용과 30Hz 원점 지연을 실기기에서 잰 적이 없어요](images/overview-1.svg)

```text
① Target 50개의 프레임 비용 (맥 M1 · Core 계산만)
  8.3ms    120Hz 한 프레임 예산
  5.72ms   settleDuration × 50 (spring.basic, N=50)   SwiftUI 그리기 비용은 빠진 값이에요
② 30Hz에서 원점이 열리는 시각 (코드 추정)
  33.3ms   간격 > steadyInterval 25ms               안정 프레임이 매번 0으로 돌아가요
  약 267ms maxWait 250ms 분기로만 열려요            약 8프레임 뒤
둘 다 실기기에서 잰 적이 없어요
```

- 맥 벤치는 Core 계산(`settleDuration`, `sample`)만 재요. 기기의 A17 Pro 비용과 SwiftUI가 그리는 비용은 빠져 있어요(근거 3).
- 267ms는 33.3ms 간격 프레임 열을 코드로 따라간 추정이에요(`PulsePlayback.swift:277-282`).

### ② 측정 방법: 데모 측정 화면의 앱 안 지표와 xctrace로 칸마다 5회 재요

![② 측정 방법: 데모 측정 화면의 앱 안 지표와 xctrace로 칸마다 5회 재요](images/overview-2.svg)

```text
기기 i (iPhone 15 Pro Max · iOS 26.3), 칸마다 5회
  N 10 · 50              spring.basic · spring.medium · bezier.out
  120 · 60 · 30Hz 시도   60Hz는 저전력 모드, 30Hz는 데모 힌트
  ┌ 앱 안 지표 (Wi-Fi)          ┌ xctrace (USB, Q3)
  │ 25ms 초과 간격 수           │ Animation Hitches
  │ 원점까지 시간               │ Time Profiler (CPU)
signpost .animationBegin ~ .end로 재생 구간만 집계해요
판정 기준(Q4): hitch 비율 5ms/s 이상이면 문제
```

- 앱 안 지표는 Wi-Fi만으로 반복할 수 있어요. xctrace는 지금 기기가 Offline으로 보여 USB 연결이 필요해요(Q3).
- 저전력 모드와 '프레임률 제한'은 60Hz 상한이에요. 30Hz는 데모의 `preferredFrameRateRange` 힌트로 시도해요(D-4).

### ③ 의심 구조: Target마다 프레임마다 `settleDuration`을 다시 계산해요

![③ 의심 구조: Target마다 프레임마다 settleDuration을 다시 계산해요](images/overview-3.svg)

```text
Target마다, 프레임마다 도는 경로
  TimelineView × N
    → frame()
    → finishIfSettled()       캐시 없이 모든 Segment를 돌아요
    → settleDuration          프레임당 O(N × 전체 Segment)
                              N 5배 → 24~28배
bounce 0 Spring은 0.001초씩 도는 루프로 정착 시간을 구해요
```

- `finishIfSettled()`는 재생 중이면 호출마다 `plan.settleDuration`을 다시 구해요(`PulsePlayback.swift:235-245,345-355`).
- 24~28배는 맥 벤치에서 `settleDuration`만 쟀을 때 N=10 대비 N=50의 배수예요(spring.basic 27.6, spring.medium 24.4, bezier.out 24.3).

### ④ 경계: 재고 판정한 뒤에만 고치고, 공개 API는 그대로예요

![④ 경계: 재고 판정한 뒤에만 고치고, 공개 API는 그대로예요](images/overview-4.svg)

```text
재고 판정한 뒤에만 고쳐요
  측정 → 판정 (Q4) → 조건부 R8 · R9
공개 API는 그대로예요
30Hz OriginRule 조정은 별도 기획 (Q6)
안 해요
  UIKit Renderer   Pulse Inspector
저전력 · 프레임률 제한은 60Hz 상한이라 30Hz를 못 만들어요
```

- R8 · R9는 4단계 판정에서 Core 계산이 원인으로 나올 때만 해요.
- 원점 규칙 상수를 바꾸거나 프레임 공급 구조를 바꾸는 일은 별도 기획이에요(Q6).

## 요약

데모에 성능 측정 화면을 더하고, 기기 i에서 화면 갱신률 · Target 수 · 이징별로 재요. 결과로 개선 여부를 판정하고, Core 계산이 원인이면 `settleDuration` 반복 계산을 없애요. 지금은 기획 단계이고 코드는 바꾸지 않았어요.

### 범위

| 구분 | 내용 |
| --- | --- |
| 한다 | 데모에 성능 측정 화면을 더하고 프레임 간격 지표와 재생 구간 signpost를 둬요(R1, R2, R3) |
| 한다 | 30Hz 프레임 열에서 원점이 열리는 시각을 테스트로 고정해요(R4) |
| 한다 | 기기 측정 매트릭스(프레임 드롭 · CPU · 원점까지 시간)를 돌리고 판정해요(R5, R6, R7) |
| 한다 | 판정이 "Core 계산이 원인"일 때만 개선 단계를 해요(R8, R9) |
| 한다 | 측정 결과로 알려진 한계 문서(`timeline-initial-playback-troubleshooting.md:92`)를 고쳐요(R10, D-7) |
| 안 한다 | UIKit Renderer, Pulse Inspector. 측정 뒤 별도 기획 후보예요 |
| 안 한다 | 공개 API 모양 바꾸기, 0.3.0 문법 다시 열기 |
| 안 한다 | 01 스펙이 정한 구조(Target별 TimelineView, 원점 규칙 B, Core는 Observation 안 씀) 바꾸기 |
| 안 한다 | macOS 프레임 특성 측정(01 스펙 확인 못 한 것 ⑧), 다른 시스템 애니메이션 떨림 측정(⑤) |
| 정하지 않은 것 | 30Hz 원점 지연 개선(`OriginRule` 기준 조정)을 할지와 방식(Q6) |
| 정하지 않은 것 | CADisplayLink 단일 공급원 비교 실험(01 스펙 `tech-spec.md:301`이 별도 스펙으로 넘긴 일). R8 뒤에도 기준을 넘을 때만 따로 기획해요(Q6) |

### 남은 결정

| 번호 | 질문 | 추천 |
| --- | --- | --- |
| Q1 | "30Hz"를 시스템 갱신률이 내려간 경우로 보고, 앱이 느려 간격이 늘어난 경우는 Fixture(R4)로 함께 다룰까요? | 네 |
| Q2 | 데모 타깃에 `CADisableMinimumFrameDurationOnPhone = YES`를 항상 켜 둘까요? | 네 |
| Q3 | xctrace로 기록할 때(4단계)만 기기를 USB로 연결해 주실 수 있나요? | 네 |
| Q4 | 문제 판정 기준을 "120Hz · N=50에서 hitch 시간 비율 5ms/s 이상, 또는 앱 안 지표의 25ms 초과 간격이 재생마다 1개 이상"으로 할까요? | 네 |
| Q5 | Core 마이크로 벤치는 저장소에 남기지 않고, 잴 때만 임시 테스트로 돌려 수치를 스펙에 적을까요? | 네 |
| Q6 | 30Hz 원점 지연이나 TimelineView 공급 구조가 문제로 나오면 이 스펙에 넣지 않고 별도 기획으로 할까요? | 네 |
| Q7 | 01 스펙의 "확인 못 한 것" 행은 고치지 않고, 03 스펙이 맡는 행만 가리킬까요? | 네 |
| Q8 | 4단계 판정을 60Hz 앱 안 지표로 닫고, xctrace(USB) hitch · CPU 기록은 하지 않을까요? | 네(답함, D-13) |
| Q9 | `settleDuration`을 재생마다 한 번만 계산하는 개선(R8)은 판정과 상관없이 할까요? | 네(답함, D-13) |
| Q10 | 지금까지(1~3단계)를 `perf/measurement` 브랜치로 커밋하고 PR을 열까요? 7단계 한계 문서 수정도 같은 PR에 넣어요 | 네(답함, D-13) |

### 확인 못 한 것

| 무엇 | 왜 못 했나 | 영향 받는 곳 | 확인할 방법 |
| --- | --- | --- | --- |
| TimelineView `context.date`가 실제 표시 시각인지 | 공식 서술이 없어요(01 스펙 `tech-spec.md:117`) | R2, D-3 | 앱 안 지표의 25ms 초과 수와 xctrace hitch 수를 같은 재생에서 비교해요 |
| 여러 TimelineView가 같은 date를 받는지, `.animation` 스케줄의 실제 주기 | 공식 서술이 없어요(01 스펙 ②③) | R2, R8 | 50 Target 평가가 2ms를 넘으면 `sameFrameWindow` 묶기가 깨질 수 있어요(추론). 측정 화면에 프레임 간격 분포를 함께 보여 줘요 |
| Wi-Fi 기기에서 `xctrace record`가 되는지 | 기기가 `xctrace list devices`에서 Offline이고 공식 근거가 없어요 | R6, Q3 | USB 연결 뒤 `xctrace list devices` |
| 실기기 Animation Hitches의 Deferred 실패가 Xcode 27 · iOS 26.3에서도 나는지 | 보고는 Xcode 16.1 · iOS 18.1 기준이에요 | R6 | 4단계에서 기록해 보고 우회 방법을 적어요 |
| hitch 테이블의 스키마 · 컬럼 이름 | 공식 자료가 없어요. Xcode 26 이후 `--template` export 오류 보고도 있어요(비공식) | R6 | 실제 trace에 `export --toc`. `toc` · `show` · `triage` 서브커맨드는 Xcode 27.2부터라 로컬 27.0에서는 `export`만 써요 |
| SwiftUI 템플릿이 데이터 0건이라는 보고(Xcode 26.2) | 포럼 본문을 읽지 못했어요 | R6(보조 도구) | 4단계에서 시도해요 |
| `TimelineView(.animation)`이 키 · 120Hz 힌트와 상관없이 16.7ms 간격인 이유 | 공식 서술을 찾지 않았어요. 같은 앱의 힌트 CADisplayLink는 8.36ms를 받았어요(근거 3) | R5, D-11 | 별도 기획(D-11)에서 SwiftUI 기본 애니메이션 · CADisplayLink 공급원과 비교해요 |
| '원점까지' 값(10~36ms)이 안정 프레임 2번의 최소(약 33ms)보다 짧게 나오는 이유 | 지표는 탭 때 `Date()`와 측정용 TimelineView의 `context.date` 차이예요. 두 시각의 기준이 다를 수 있어요(추론) | R2, D-3 | 같은 재생을 xctrace signpost 구간과 비교해요 |
| A17 Pro의 Core 계산 비용과 SwiftUI 그리기 비용 | 맥 M1에서 Core만 쟀어요 | R7, Q4 | 4단계 Time Profiler |
| N² 가설과 30Hz 267ms 추정 | 코드 추적과 맥 벤치뿐이에요 | R4, R8 | 1단계 테스트, 4단계 측정 |
| 50줄을 `List` · `LazyVStack`에 넣었을 때 화면 밖 줄의 unmount 영향 | 확인하지 않았어요 | D-2 | 한 화면에 다 들어가는 `VStack`으로 피해요 |
| 저전력 모드가 30Hz까지 내리는지 | 공식 자료는 60Hz 상한이고 반대 주장은 근거가 없어요 | Q1, R6 | 4단계에서 관찰만 기록해요 |
| hitch 등급 기준이 자료마다 다름(WWDC20 5ms/s, Organizer 10ms/s) | 두 기준의 맥락 차이를 설명한 공식 자료가 없어요 | Q4 | 사용자가 정해요 |
| 데모 `SWIFT_VERSION = 5.0`의 영향 | 확인하지 않았어요(`project.pbxproj:286,319`) | 2단계 빌드 | 2단계 빌드 |
| 실기기 설치의 서명 팀 값 | 값은 읽지 않았어요. 키 이름(`DEVELOPMENT_TEAM`)만 확인했어요 | 4단계 설치 | 4단계에서 `devicectl` 설치로 확인해요 |
| xctrace 저장에 수 분이 걸리고, 중간에 끊으면 빈 trace가 남는다는 보고 | 비공식 보고예요 | R6 | 4단계에서 `--time-limit`로 기록을 끝까지 기다려요 |

## 개념 정리

| 개념 | 한 줄 뜻 | 이 기능에서 왜 필요한가 | 자세한 곳 |
| --- | --- | --- | --- |
| 프레임 간격 | Target의 `TimelineView(.animation)`이 받는 `context.date`의 차이예요. 120Hz 8.3ms, 60Hz 16.7ms, 30Hz 33.3ms | 원점 판정과 시간 누적이 이 값만 봐요 | 근거 1 주제 2 |
| 원점 규칙(`OriginRule`) | steadyInterval 25ms, steadyCount 2, maxWait 250ms, maxStep 1/30초, sameFrameWindow 2ms | 30Hz에서는 25ms 기준을 넘지 못해 maxWait로만 열려요 | `OriginRule.swift:26-30` |
| 원점까지 시간 | Replay를 누른 시각(`Date()`)부터, 측정용 TimelineView가 `playback.state`가 armed를 벗어난 것을 처음 본 프레임의 `context.date`까지예요 | R2 지표이고 R4 기대값이에요 | `PulsePlayback.swift:247-291` |
| `settleDuration` | 모든 track · Segment의 정착 시각 중 가장 늦은 값이에요. 캐시 없는 계산 프로퍼티예요 | Target N개가 프레임마다 각각 불러 N²에 가까워요 | `MotionPlan+Sample.swift:11-22` |
| 임계 감쇠 Spring | bounce 0(quick · basic · small · slow)이면 감쇠비가 1이고, 정착 시간을 0.001초씩 올리는 루프로 구해요 | 맥 벤치에서 가장 비싼 경우예요 | `SpringCurve.swift:76-84`, `Easing.swift:89-98` |
| hitch 시간 비율 | 재생 구간 동안 hitch에 쓴 시간(ms/s)이에요. commit hitch는 앱 메인 스레드, render hitch는 render server가 원인이에요 | Q4 판정 기준이에요 | 근거 2 1-d |
| animation signpost | `os_signpost(.animationBegin, …)`으로 열고 같은 log · name · signpostID의 `.end`로 닫는 구간이에요. iOS 14+ | Instruments가 재생 구간만 집계해요 | 근거 2 2-b |
| `CADisableMinimumFrameDurationOnPhone` | `true`가 아니면 iPhone은 60Hz를 넘어 그리지 않아요 | 120Hz 측정의 전제예요(Q2) | 근거 2 3-c |
| `preferredFrameRateRange` | 데모 CADisplayLink에 30/30/30 힌트를 줘요. 강제는 못 해요 | 기기에서 30Hz를 만들 유일한 후보예요 | 근거 2 3-b |

## 요구사항과 동작

| 번호 | 조건 | 결과 | 예외 · 비고 | 결정 |
| --- | --- | --- | --- | --- |
| R1 | 데모 목록 "검증" 섹션에서 '성능 측정' 화면을 열면 | Target N개(기본 50, 10 선택)를 한 화면에 모두 보이는 줄로 그리고 stagger로 재생해요. 이징은 spring.basic · spring.medium · bezier.out 중에서 고르고 Replay로 다시 재생해요 | 공개 API만 써요. 줄마다 이름 Target(`@PulseTarget("row-i", .hidden)`)을 두고, 부모가 `Timeline(nodes:)`와 `TimelineNode.stagger`로 재생해요. Timeline 결과 빌더에는 `for` 반복(`buildArray`)이 없어요(`Timeline.swift:31-46`) | D-2, D-3 |
| R2 | 재생할 때마다 | 화면에 프레임 수, 평균 간격, 최대 간격, 25ms 초과 간격 수, 원점까지 시간(ms)을 보여 줘요 | 간격은 데모 쪽 `TimelineView(.animation)`의 `context.date`로 재요. 원점 시각은 `playback.state`가 armed를 벗어난 첫 프레임이에요 | D-3 |
| R3 | 재생이 시작되고 끝날 때 | `os_signpost(.animationBegin)`으로 열고 같은 log · name · signpostID의 `os_signpost(.end)`로 닫아 Instruments가 재생 구간만 집계하게 해요 | 끝은 `onCompletion`에서 닫아요. 짝이 맞지 않으면 아무것도 기록되지 않아요 | D-1 |
| R4 | 33.3ms 간격 프레임 열을 원점 규칙에 넣으면 | 원점이 maxWait 분기로만 열리는 것(약 267ms, 약 8프레임 뒤)을 Fixture로 고정해요 | 지금 동작을 고정하는 특성 테스트이고 Sources는 바꾸지 않아요. 끊긴 프레임이 `maxStep`으로 잘리는 동작은 이미 `PulsePlaybackTests.swift:37-45`가 고정해요 | D-4 |
| R5 | 120Hz 조건을 잴 때 | 데모 앱 Info.plist에 `CADisableMinimumFrameDurationOnPhone = true`가 들어가요 | 키를 켜도 Pulse의 `TimelineView(.animation)` 간격은 16.7ms예요(근거 3). 120Hz로 그리는 일은 별도 기획이에요 | Q2, D-9, D-10, D-11 |
| R6 | 측정 매트릭스 | 기기 i에서 화면 갱신(120Hz · 저전력 모드 60Hz · 30Hz 시도) × N(10 · 50) × 이징 3종을 칸마다 5회 재요. 앱 안 지표, hitch 시간 비율, CPU(Time Profiler)를 적고 재현 절차를 명령까지 남겨요 | 30Hz를 만들지 못하면 "재현 못 함"과 시도한 방법을 적어요. 120Hz · 30Hz는 힌트로 만들지 못해 60Hz 칸만 재요(D-11) | D-1, D-4, D-8, D-11 |
| R7 | 측정이 끝나면 | 개선 여부와 원인(Core 계산, SwiftUI 갱신, 원점 지연)을 판정해 기록해요 | 기준은 Q4예요 | Q4 |
| R8 | (조건부) R7에서 Core 계산이 원인이면 | 재생 하나에서 `settleDuration`을 한 번만 계산해 프레임당 비용이 N에 비례해요 | 공개 API와 동작은 그대로예요. `MotionTrack.swift:24-26,39`과 `Transition+Pulse.swift:70`의 호출은 재생 프레임 경로가 아니라 다루지 않아요 | D-5(대체됨: D-13), D-13 |
| R9 | (조건부) R8 뒤에도 기준을 넘으면 | 임계 감쇠 Spring(bounce 0)의 정착 시간 계산 비용을 줄여요 | 정착 시간 값은 지금 루프 결과와 같아야 해요. 기본 duration과 사용자가 지정한 duration 모두에서 확인해요 | D-6(대체됨: D-13), D-13 |
| R10 | 마지막에 | 검증 명령이 모두 통과하고, 개선했다면 기기에서 다시 재고, `timeline-initial-playback-troubleshooting.md:92`의 한계 문장을 측정 결과로 고쳐요 | | D-7 |

## 구현 설계

![성능 측정과 개선 아키텍처 변경(안)](images/performance-measurement-arch-plan.svg)

```text
범례 (안): + 추가   ~ 변경   - 삭제   (그대로) 바꾸지 않고 씀   지운 멤버는 [-…-]

데모 앱                 ~ ContentView  DemoDestination에 성능 측정 case · 검증 섹션 link
                        + PerformanceMeasurementView  N줄(10 · 50) stagger · 이징 3종 · 간격 지표 · signpost · 30Hz 힌트
                        ~ project.pbxproj  CADisableMinimumFrameDurationOnPhone (Q2)
Pulse (SwiftUI 어댑터)  (그대로) PulseTargetModifier  Target마다 TimelineView(.animation)
PulseCore Playback      ~ PulsePlayback  (조건부 R8) settleDuration 한 번 계산해 저장
                        (그대로) OriginRule  25ms · 2 · 250ms · 1/30초 · 2ms
PulseCore Evaluator     (그대로) MotionPlan+Sample  sample · settleDuration
                        ~ SpringCurve  (조건부 R9) 임계 감쇠 정착 시간 · progress · settleLength
테스트                  ~ OriginRuleTests  30Hz(33.3ms) Fixture

흐름: ContentView → PerformanceMeasurementView(이동), PerformanceMeasurementView → PulseTargetModifier(pulseTarget × N), PerformanceMeasurementView → PulsePlayback(play() · state), PulseTargetModifier → PulsePlayback(values(for:frame:)), PulsePlayback → OriginRule(원점 판정), PulsePlayback → MotionPlan+Sample(sample · settleDuration), MotionPlan+Sample → SpringCurve, OriginRuleTests → PulsePlayback(33.3ms 프레임 열)
```

### 레이어별로 둘 것

main `c845417` 기준이에요.

| 레이어 | 추가 | 변경 | 그대로 씀 |
| --- | --- | --- | --- |
| 데모 앱 | `PerformanceMeasurementView`(`Demo/PulseDemo/PulseDemo/View/`, 이름은 안) | `ContentView` · `DemoDestination` case 세 곳(`ContentView.swift:43-45,48-105,143-231`). `project.pbxproj` Info 설정(Q2) | `PreviewCanvas`(`EasingPreviewComponents.swift:11`), Spike 화면 |
| Pulse (SwiftUI 어댑터) | 없음 | 없음 | `PulseTargetModifier`(`View+PulseTarget.swift:26`), `SwiftUITargetStore`(`:38-46`), `SwiftUITargetRegistry` |
| PulseCore Playback | 없음 | (조건부 R8) `PulsePlayback`(`PulsePlayback.swift:98,215,345-355`) | `OriginRule`(`OriginRule.swift:8-37`), `PlaybackCoordinator` |
| PulseCore Evaluator | 없음 | (조건부 R9) `SpringCurve.settlingTime`(`SpringCurve.swift:76-84`) | `MotionPlan+Sample` |
| 테스트 | 없음 | `OriginRuleTests`의 Fixture 배열(`OriginRuleTests.swift:19-30`) | `PulsePlaybackTests`(`:37-45` maxStep), `EvaluatorTests`(`:38-43` Spring) |

### 측정 절차(안)

| 순서 | 명령 · 방법 | 비고 |
| --- | --- | --- |
| 1 | `xcodebuild … -configuration Release -destination 'id=<UDID>' -allowProvisioningUpdates build`, `xcrun devicectl device install app`, `xcrun devicectl device process launch` | 이 세션에서 Debug 설치 · 실행이 Wi-Fi로 종료 코드 0이었어요(근거 3) |
| 2 | 측정 화면에서 칸마다 5회 Replay하고 앱 안 지표를 적어요 | Wi-Fi로 돼요 |
| 3 | `xcrun xctrace record --device <UDID> --template "Animation Hitches" --time-limit 30s --output <경로>.trace --launch -- <번들ID>` | USB 연결(Q3). Template 오류면 `--instrument`로 지정해요. 시뮬레이터 기록에는 hitch 테이블이 없어요 |
| 4 | `xcrun xctrace export --input <경로>.trace --toc`로 스키마를 확인한 뒤 `--xpath`로 hitch 테이블을 내보내요 | export는 XML만 돼요 |
| 5 | 같은 방법으로 Time Profiler를 기록해 CPU와 `settleDuration` 비중을 봐요 | |

### 원점 규칙에 30Hz를 넣었을 때

| 프레임 | 시각 | 간격 | steadyFrames | 결과 |
| --- | --- | --- | --- | --- |
| 1 | 0ms | — | — | `allPresentedAt` 기록 |
| 2~8 | 33.3 ~ 233.3ms | 33.3ms > 25ms | 0 | 대기 |
| 9 | 약 266.7ms | 33.3ms | 0 | `timestamp − allPresentedAt ≥ 250ms`로 running |

이 표는 `PulsePlayback.swift:247-291`을 따라간 추정이에요. 1단계 Fixture가 실제 값을 고정해요.

## 결정과 질문

### 결정

| 번호 | 결정 | 이유 | 정한 사람 · 날짜 | 반영한 곳 |
| --- | --- | --- | --- | --- |
| D-1 | 측정은 앱 안 지표(R2)와 xctrace(Animation Hitches · Time Profiler)를 함께 써요 | (추천) 앱 안 지표는 Wi-Fi로 반복할 수 있고 원점 규칙과 같은 출처를 봐요. / xctrace만: 지금 기기가 Offline이고 Deferred 기록 실패 보고가 있어요. / XCTest(`XCTOSSignpostMetric`, `XCTHitchMetric`): 기기가 iOS 26.3이라 둘 다 쓸 수 있지만 UI 테스트 타깃이 없어 새로 만들어야 해요 | 기획 · 2026-12-05 | R2, R3, R6 |
| D-2 | 측정 화면은 lazy가 아닌 `VStack`에 50줄을 한 화면에 다 들어가게 그려요(줄 높이 약 16pt) | (추천) 화면 안에서 Target N개가 모두 마운트돼요. / `List` · `LazyVStack`: 화면 밖 줄이 `onDisappear`로 unmount되어 N이 흔들릴 수 있어요(코드 조사 확인 못 함). / 스크롤 `VStack`: 화면 밖 TimelineView가 갱신되는지 몰라요 | 기획 · 2026-12-05 | R1 |
| D-3 | 프레임 간격은 데모 쪽 `TimelineView(.animation)`의 `context.date`로 재요 | (추천) 원점 규칙과 같은 출처이고 Spike 화면의 관례예요(`SpikeScenarioViews.swift:277-287`). / 데모 CADisplayLink `targetTimestamp`: 누락 프레임을 셀 수 있지만 Pulse가 받는 date와 출처가 달라요. `context.date`가 표시 시각인지는 확인 못 했으니 xctrace hitch와 비교해요 | 기획 · 2026-12-05 | R2 |
| D-4 | 30Hz는 Fixture 테스트(R4)와 기기의 데모 CADisplayLink `preferredFrameRateRange` 30 힌트 토글, 두 방법으로 확인해요 | (추천) 저전력 모드와 '프레임률 제한'은 공식 자료상 60Hz 상한이고 열 상태는 조절할 수 없어요. 데모 코드는 `check-core-imports.sh`의 검사 대상(Sources) 밖이에요 | 기획 · 2026-12-05 | R4, R6 |
| D-5 | 대체됨: D-13. (R8) `PulsePlayback.init`에서 `plan.settleDuration`을 한 번 계산해 저장하고, `finishIfSettled`(`:349`)와 `settledValues`(`:215`)가 그 값을 써요 | (추천) `plan`이 `let`이라 값이 바뀌지 않고 한 파일만 고쳐요. / `MotionPlan`이 compile 때 저장: 모든 호출처가 이득을 보지만 Plan 모양과 컴파일러를 고쳐야 해요. / 전역 메모: Swift 6에서 잠금이 필요해요 | 기획 · 2026-12-05 | R8, 5단계 |
| D-6 | 대체됨: D-13. (R9) 기본은 바꾸지 않아요. R8 뒤에도 기준을 넘으면 감쇠비 1일 때 정착 시각을 닫힌 식으로 구하되 지금 루프와 같은 값을 내게 해요 | (추천) 맥 벤치에서 `sample` × 50은 0.038ms라 R8 뒤 남는 비용은 작을 것으로 봐요(추론). / Segment에 정착 시간 저장: Segment 모양이 바뀌어요. / 메모: D-5의 전역 메모와 같은 동시성 문제가 있어요 | 기획 · 2026-12-05 | R9, 6단계 |
| D-7 | 측정 결과로 `timeline-initial-playback-troubleshooting.md:92`의 한계 문장을 고쳐요 | 그 문장이 "30Hz는 아직 측정하지 않았다"고 적고 있어서, 측정한 뒤에는 결과와 맞춰야 해요 | 기획 · 2026-12-05 | R10, 7단계 |
| D-8 | 데모에 자동 측정을 둬요. 실행 인자 `-perf-autorun`이면 측정 화면을 바로 열고 N(10 · 50) × 이징 3종을 칸마다 `-perf-runs`회(기본 5) 재생해 `PERF` 줄을 `NSLog`로 남겨요. `-perf-30hz` · `-perf-120hz`는 힌트를 켜요 | (추천) 매트릭스가 최대 90회라 손으로 누르기 어렵고, `devicectl device process launch --console … -- -perf-autorun` 명령 하나로 재현돼요. / 손으로 Replay: 재현 절차가 사람에 달려요. `print`는 콘솔에서 버퍼에 묶여 보이지 않아 `NSLog`를 써요 | 사용자 · 2026-12-05 | R1, R2, R6, 2단계 |
| D-9 | 120Hz 키는 별도 파일 `Demo/PulseDemo/PulseDemo-Info.plist`에 두고 `INFOPLIST_FILE`로 생성 Info와 합쳐요 | `INFOPLIST_KEY_CADisableMinimumFrameDurationOnPhone = YES`는 빌드한 앱에 키가 들어가지 않았어요(`PlistBuddy` 종료 코드 1). 별도 파일은 키가 `true`로 들어가고 생성 값(번들 ID · 실행 화면)도 남아요. 파일은 동기화 폴더(`PulseDemo/PulseDemo`) 밖이라 리소스로 복사되지 않아요 | 구현 · 2026-12-05 | R5, 3단계 |
| D-10 | 3단계 완료 조건을 "빌드한 앱 Info.plist에 키가 `true`이고, 기기에서 120Hz 힌트 CADisplayLink가 약 8.3ms 간격을 받는다"로 바꿔요 | 처음 조건(측정 화면 평균 약 8.3ms)은 키가 아니라 `TimelineView(.animation)`의 60Hz 간격 때문에 채울 수 없어요(근거 3) | 사용자 · 2026-12-05 | R5, 3단계 |
| D-11 | 화면 갱신률(120Hz로 그리기, 30Hz 재현)은 이 스펙에서 더 다루지 않고 별도 기획으로 넘겨요 | 키 · 힌트와 상관없이 Pulse 프레임이 16.7ms 간격이라 이 스펙의 120 · 30Hz 칸은 만들 수 없어요. 사용자가 "헤르즈 관련은 패스"라고 정했어요(2026-12-06) | 사용자 · 2026-12-05, 2026-12-06 | R5, R6, Q6 |
| D-12 | 남은 일(4단계 xctrace · 판정, 5~7단계)은 기획만 하고 구현을 멈춰요 | 사용자 요청 "더할거있는지 파악해 기획만만들고"(2026-12-06) | 사용자 · 2026-12-06 | 4~7단계 |
| D-13 | R8 · R9와 7단계는 0.4.0 출시 스펙(`docs/04_release-0-4-0/tech-spec.md`)으로 옮겨요. 방식은 04 D-3(`MotionPlan`이 정착 시각을 저장) · D-4(`Segment`가 Spring 곡선을 저장)이고 D-5 · D-6 대신 써요. 2단계 signpost 확인과 4단계 xctrace · Time Profiler · 판정 항목은 하지 않아요 | 사용자가 0.4.0 출시로 묶어 전체 승인했어요(2026-12-06). D-5는 `MotionTrack` · Transition 경로를 남기고, D-6은 루프 값과 같게 만들기 어려워요. 60Hz 앱 안 지표가 Q4 기준 안이에요(근거 3) | 사용자 · 2026-12-06 | R8, R9, R10, 2 · 4~7단계 |

### 질문

| 번호 | 질문 | 추천 | 이유 | 답 |
| --- | --- | --- | --- | --- |
| Q1 | "30Hz"를 시스템 갱신률이 내려간 경우로 보고, 앱이 느려 간격이 늘어난 경우는 Fixture(R4)로 함께 다룰까요? | 네 | 코드는 두 경우를 구분하지 않고 간격만 봐요(`PulsePlayback.swift:277`). "저전력 · ProMotion 끔"은 60Hz 상한이라 30Hz가 나오지 않아요(근거 2 3-a) | 승인 때 추천 채택 (2026-12-05) |
| Q2 | 데모 타깃에 `CADisableMinimumFrameDurationOnPhone = YES`를 항상 켜 둘까요? | 네 | 이 키가 없으면 iPhone은 60Hz를 넘지 않아 120Hz 비용을 잴 수 없어요. 01 스펙의 "저전력에서도 16~17ms" 관찰도 키가 없어서일 수 있어요 | 승인 때 추천 채택 (2026-12-05) |
| Q3 | xctrace로 기록할 때(4단계)만 기기를 USB로 연결해 주실 수 있나요? | 네 | 지금 `xctrace list devices`에서 기기가 Offline이고 Wi-Fi 기록 근거를 찾지 못했어요. 앱 안 지표는 Wi-Fi로 재요 | 승인 때 추천 채택 (2026-12-05) |
| Q4 | 문제 판정 기준을 "120Hz · N=50에서 hitch 시간 비율 5ms/s 이상, 또는 앱 안 지표의 25ms 초과 간격이 재생마다 1개 이상"으로 할까요? | 네 | WWDC20 기준(5ms/s 미만 양호)이 개발 중 측정에 가까워요. Organizer 기준(10 이하 양호)은 현장 집계용으로 보여요. 자료가 달라 직접 정해야 해요 | 승인 때 추천 채택 (2026-12-05) |
| Q5 | Core 마이크로 벤치는 저장소에 남기지 않고, 잴 때만 임시 테스트로 돌려 수치를 스펙에 적을까요? | 네 | 예전 `Benchmarks/PulseRuntimeBaseline`도 머지 뒤 지웠어요(01 스펙 `tech-spec.md:516,580,614`). 시간을 재는 테스트는 CI에서 흔들려요 | 승인 때 추천 채택 (2026-12-05) |
| Q6 | 30Hz 원점 지연이나 TimelineView 공급 구조가 문제로 나오면 이 스펙에 넣지 않고 별도 기획으로 할까요? | 네 | `OriginRule` 기준을 바꾸려면 120Hz · 가변 주사율 검증이 따로 필요해요. CADisplayLink는 Sources에서 금지라 검사 스크립트를 바꾸는 일이 따라와요(`check-core-imports.sh:19`) | 승인 때 추천 채택 (2026-12-05) |
| Q7 | 01 스펙의 "확인 못 한 것" 행은 고치지 않고, 03 스펙이 맡는 행(②③④⑥⑦)만 가리킬까요? | 네 | 01은 끝난 스펙이에요. ① 표시 시각은 R2 · xctrace 비교로, ⑤ 떨림 · ⑧ macOS는 안 해요 | 승인 때 추천 채택 (2026-12-05) |
| Q8 | 4단계 판정을 60Hz 앱 안 지표로 닫고, xctrace(USB) hitch · CPU 기록은 하지 않을까요? | 네 | 60Hz에서 N=50 · 이징 3종 30회 모두 25ms 초과 간격이 0이라 Q4의 앱 안 기준 안이에요(근거 3). 120Hz는 만들 수 없어(D-11) xctrace로 볼 칸이 60Hz뿐이에요. 대신 CPU 비중과 signpost 구간은 확인 못 한 채로 남아요 | 네. 04 스펙 Q10으로 전체 승인에 포함했어요 (2026-12-06) |
| Q9 | `settleDuration`을 재생마다 한 번만 계산하는 개선(R8)은 판정과 상관없이 할까요? | 네 | 프레임은 밀리지 않았지만 맥 M1에서 N=50 · spring.basic이 프레임마다 5.72ms를 써요(근거 3). 60Hz 예산 16.7ms의 약 3분의 1이라 다른 UI가 무거운 앱에서는 밀릴 수 있어요(추론). 한 파일이고 공개 API · 동작은 그대로예요(D-5). R9는 R8 뒤 벤치로 다시 정해요 | 네. 04 스펙 R6 · R7로 옮겼어요(D-13) (2026-12-06) |
| Q10 | 지금까지(1~3단계)를 `perf/measurement` 브랜치로 커밋하고 PR을 열까요? 7단계 한계 문서 수정도 같은 PR에 넣어요 | 네 | 1~3단계는 검증 명령이 모두 종료 코드 0이에요. 한계 문서(`timeline-initial-playback-troubleshooting.md:92`)에 넣을 결과(30Hz는 힌트로 못 만듦, 1단계 테스트로 266.7ms 고정, TimelineView 16.7ms)가 이미 나왔어요 | 커밋 · 푸시 됨(`94c08b9` · `e93e5e9`). PR은 0.4.0 PR로 합치고 한계 문서는 04 6단계에서 고쳐요 (2026-12-06) |

## 개발 체크리스트

검증 명령: `swift build` (`.github/workflows/ci.yml:24`), `swift test` (`ci.yml:26`), `sh Scripts/check-core-imports.sh` (`ci.yml:28`), `xcodebuild -project Demo/PulseDemo/PulseDemo.xcodeproj -scheme PulseDemo -configuration Release -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build -quiet` (`ci.yml:40-46`), `sh Scripts/build-docs.sh .build/docs-site Pulse` (`.github/workflows/docs.yml:26`)

### 1. 30Hz 원점 특성 테스트 (R4)

대상: 테스트 `Tests/PulseCoreTests/OriginRuleTests.swift`(Fixture 배열 `:19-30`)

건드리지 않을 것: Sources 전체, Demo, `PulsePlaybackTests`

완료 조건: `swift test --filter OriginRuleTests` 종료 코드 0

- [x] 검사 먼저: 30Hz Fixture의 origin을 "안정 프레임 2개로 열린다"(세 번째 프레임)로 적어 지금 코드에서 실패하는지(종료 코드 1) 봐요. 이 실패가 알려진 한계의 재현이에요. 그다음 origin을 maxWait 분기 값으로 고쳐 통과시켜요 — 확인: origin 66_667로 `swift test --filter OriginRuleTests` 종료 코드 1(`30Hz` 케이스 `origin == fixture.origin` 실패), 266_667로 고친 뒤 종료 코드 0 (커밋 전)
- [x] 33.3ms 간격(`0, 33_333, 66_667, …`) Fixture를 기존 방식으로 더해요 — 확인: `OriginRuleTests.swift:30-35`, `swift test --filter OriginRuleTests` 종료 코드 0 (커밋 전)

### 2. 성능 측정 화면 (R1, R2, R3)

대상: 데모 `Demo/PulseDemo/PulseDemo/View/PerformanceMeasurementView.swift`(새 파일), `Demo/PulseDemo/PulseDemo/App/ContentView.swift`

건드리지 않을 것: Sources, Tests, Spike 화면, `project.pbxproj`

완료 조건: 데모 Release `xcodebuild` 종료 코드 0

눈 확인: Simulator의 '성능 측정' 화면에서 50줄이 한 화면에 보이고, Replay 뒤 지표 5개가 숫자로 바뀌어요.

- [x] 검사 먼저: `ContentView`에 case와 link를 먼저 넣고 `xcodebuild`가 실패하는지(화면 타입 없음) 봐요. 화면을 더한 뒤 종료 코드 0을 봐요 — 확인: 화면 파일을 뺀 채 데모 Release `xcodebuild` 종료 코드 65(`cannot find 'PerformanceMeasurementView' in scope`), 더한 뒤 종료 코드 0 (커밋 전)
- [x] 줄 View마다 이름 Target을 두고, 부모가 `Timeline(nodes: [.stagger(interval:, nodes)])`로 재생해요. N(10 · 50)과 이징 3종을 고를 수 있게 해요 — 확인: `PerformanceMeasurementView.swift` `MeasurementRow` · `play(onEnd:)`, 눈 확인: 사용자가 기기 i에서 50줄이 한 화면에 들어오는 것을 봄(2026-12-05) (커밋 전)
- [x] 지표 `TimelineView`를 둬요: 프레임 수, 평균 · 최대 간격, 25ms 초과 수, 원점까지 시간 — 확인: 기기 i 콘솔 `PERF N=50 spring.basic · finished | 프레임 135 · 평균 16.5ms · 최대 16.7ms · 25ms 초과 0 · 원점까지 10.9ms` 등 30줄(근거 3), `xcrun devicectl device install app` 종료 코드 0 (커밋 전)
- [ ] `os_signpost(.animationBegin)`을 `play` 때, 같은 log · name · signpostID의 `.end`를 `onCompletion`에서 기록해요 — 코드는 넣음(`FrameProbe.begin` · `finishSignpost`). Instruments 확인은 안 함(D-13)
- [x] 데모 CADisplayLink로 30Hz 힌트 토글을 둬요(D-4) — 확인: 갱신률 힌트 Picker(힌트 없음 · 30Hz · 120Hz). 기기 i `PERF DONE 힌트 링크 평균=33.32ms`(30Hz), `=8.36ms`(120Hz), 기기 Release `xcodebuild` 종료 코드 0 (커밋 전)
- [x] 자동 측정 실행 인자 `-perf-autorun` · `-perf-runs` · `-perf-30hz` · `-perf-120hz`를 둬요(D-8) — 확인: `xcrun devicectl device process launch --console --terminate-existing --device <UDID> com.indextrown.PulseDemo -- -perf-autorun`로 `PERF` 30줄과 `PERF DONE` 출력, 그 전 기기 Release `xcodebuild` 종료 코드 0 · `devicectl device install app` 종료 코드 0 (커밋 전)

### 3. 120Hz 설정 (R5)

대상: `Demo/PulseDemo/PulseDemo.xcodeproj/project.pbxproj` 데모 타깃 Debug · Release Info 설정(`:267-272`, `:300-305` 근처), `Demo/PulseDemo/PulseDemo-Info.plist`(D-9)

건드리지 않을 것: 데모 Swift 파일, Sources

완료 조건: 데모 Release `xcodebuild` 종료 코드 0, 그리고 빌드한 앱 Info.plist에 `CADisableMinimumFrameDurationOnPhone`이 `true`이고 기기에서 120Hz 힌트 CADisplayLink가 약 8.3ms 간격을 받아요(D-10, 사용자가 바꿈)

- [x] 검사 먼저: 키를 넣기 전 기기에서 평균 간격이 16~17ms(60Hz에 묶임)인지 봐요. 키를 넣은 뒤 빌드한 앱 Info.plist에 키가 있는지 `PlistBuddy`로 보고, 기기에서 약 8.3ms인지 봐요 — 확인: 실패 기록: 키 전 `PlistBuddy -c "Print :CADisableMinimumFrameDurationOnPhone"` 종료 코드 1, 기기 평균 16.4~16.7ms(30회). 키 뒤 `true` 종료 코드 0, 측정 화면 평균은 16.2~16.7ms 그대로, 120Hz 힌트 링크 8.36ms(D-10) (커밋 전)
- [x] Q2가 "네"면 Debug · Release 두 구성에 `CADisableMinimumFrameDurationOnPhone = YES`를 넣어요 — 확인: `INFOPLIST_KEY_` 방식은 앱에 안 들어가 `INFOPLIST_FILE = "PulseDemo-Info.plist"`로 넣음(D-9), 데모 기기 Release `xcodebuild` 종료 코드 0 · 시뮬레이터 Release 종료 코드 0 (커밋 전)

### 4. 기기 측정과 판정 (R6, R7)

대상: `docs/03_performance-measurement/tech-spec.md`의 측정 결과 절

건드리지 않을 것: Sources, Demo, 커밋하는 Tests(임시 벤치 파일은 잴 때만 두고 지워요, Q5), `docs/timeline-initial-playback-troubleshooting.md`

완료 조건: `xcrun xctrace list devices` 출력에서 기기가 `Devices Offline` 밖에 나와요. 매트릭스의 모든 칸에 수치가 있거나 "재현 못 함"과 시도한 방법이 있어요. R7 판정이 기록돼 있어요

- [ ] 검사 먼저: 지금 `xctrace list devices`에서 기기가 Offline인 것을 봐요. USB로 연결한 뒤(Q3) 온라인이 되는지 봐요 — 하지 않음(D-12)
- [x] Release로 설치 · 실행하고 앱 안 지표 매트릭스를 칸마다 5회 재요 — 확인: 60Hz 칸 N(10 · 50) × 이징 3종 × 5회, 키 전 · 키 뒤 각 30줄. 120 · 30Hz 칸은 만들지 못함(D-11)(근거 3), `devicectl device install app` 종료 코드 0 (커밋 전)
- [ ] Animation Hitches로 기록하고 `export --toc`로 스키마를 확인한 뒤 hitch를 뽑아요. Deferred가 실패하면 우회한 방법을 적어요 — 안 함(D-13)
- [ ] Time Profiler로 CPU와 `settleDuration` 비중을 봐요(N=50, spring.basic) — 안 함(D-13)
- [ ] 맥 임시 벤치를 다시 돌려 수치를 적고, Q4 기준으로 판정을 적어요 — 안 함(D-13). 잠정 판정은 진행 기록에 있어요

### 5. (조건부) settleDuration 한 번만 계산 (R8)

대상: PulseCore `Sources/PulseCore/Playback/PulsePlayback.swift`

건드리지 않을 것: `MotionPlan`, `SpringCurve`, `MotionTrack`, Pulse 어댑터, 공개 API

완료 조건: `swift test` 종료 코드 0, 그리고 맥 임시 벤치에서 `PulsePlayback.values(for:frame:)` 경로(spring.basic)의 N=50 / N=10 비용 배수가 6 이하

- [ ] 검사 먼저: 임시 벤치를 `values(for:frame:)` 경로(spring.basic)로 돌려 배수가 24 이상(실패)인지 봐요. 고친 뒤 6 이하인지 봐요 — 04로 옮김(D-13)
- [ ] `init`에서 정착 시각을 저장하고 `finishIfSettled`(`:349`)와 `settledValues`(`:215`)가 그 값을 쓰게 해요 — 04로 옮김(D-13)

### 6. (조건부) 임계 감쇠 정착 시간 (R9)

대상: PulseCore `Sources/PulseCore/Evaluator/SpringCurve.swift`, 테스트 `Tests/PulseCoreTests/EvaluatorTests.swift`

건드리지 않을 것: `PulsePlayback`, `MotionPlan+Sample`, 공개 API

완료 조건: `swift test --filter EvaluatorTests` 종료 코드 0

- [ ] 검사 먼저: bounce 0 토큰 4개(quick · basic · small · slow)의 기본 duration과 지정 duration 세 개(0.2 · 0.5 · 1.0초)에서 지금 `settlingTime`을 고정하는 테스트를 더해요. 임시 벤치에서 생성 비용이 5단계 뒤에도 기준을 넘는지 봐요 — 04로 옮김(D-13)
- [ ] D-6 방식으로 루프를 없애고, 고정한 값이 그대로인지 봐요 — 04로 옮김(D-13)

### 7. 통합 확인과 한계 문서 (R10)

대상: `docs/timeline-initial-playback-troubleshooting.md:92`

건드리지 않을 것: 코드 전체

완료 조건: 검증 명령 5개 모두 종료 코드 0

- [ ] 검사 먼저: 4단계에서 기준을 넘은 칸을 재측정 대상으로 적어요. 개선 전 수치가 실패 기록이고, 개선 뒤 기기에서 다시 재 기준 안에 드는지 봐요 — 04 7단계로 옮김(D-13)
- [ ] `:92` 문장을 측정 결과(30Hz 재현 여부, 원점까지 시간)로 고쳐요 — 04 6단계로 옮김(D-13)

## 근거 1. 이 저장소 코드 조사 (main c845417, 2026-12-05)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| Target당 매 프레임 일 | Target마다 `TimelineView(.animation(paused: !isFrameDriving))` 하나를 둬요. 프레임마다 `draw(at:)`가 `coordinator.owner(of:)` 조회와 `storage.draw`를 해요 | `View+PulseTarget.swift:26,40-47` |
| 값 계산과 관찰 | `draw`가 `owner.values(for:frame:)`를 불러 `values`에 써요. `values`는 `@ObservationIgnored`라 프레임마다 변경 알림이 나가지 않고, 관찰 값은 `isFrameDriving`뿐이에요 | `SwiftUITargetStore.swift:13-17,25-26,38-46` |
| 샘플링 공유 | Timeline 하나의 Target N개가 `PulsePlayback` 하나를 공유하지만 `sample`은 Target마다 따로 불러요. 2ms 안의 호출은 같은 프레임으로 묶어요 | `PulsePlayback.swift:197-208,229-233`, `PlaybackCoordinator.swift:22-24` |
| N에 대한 비례 | running이면 호출마다 `finishIfSettled()` → `plan.settleDuration`(캐시 없는 계산 프로퍼티)을 불러 프레임당 O(N × 전체 Segment)예요 | `PulsePlayback.swift:235-245,345-355`, `MotionPlan+Sample.swift:11-22,99-107` |
| SpringCurve 생성 | `init`마다 `settlingTime`을 구하고, 감쇠비 ≥ 1이면 0.001초씩 올리는 루프예요. bounce 0 토큰은 quick · basic · small · slow예요 | `SpringCurve.swift:23-36,76-84`, `Easing.swift:89-98` |
| 종료 뒤 | finished가 되면 `isFrameDriving`이 false가 되어 TimelineView가 멈춰요 | `PulsePlayback.swift:113-115`, `SwiftUITargetRegistry.swift:68-72,95-101` |
| `settleDuration` 다른 호출처 | `MotionTrack.swift:24-26,39`, `Transition+Pulse.swift:70` | `git grep settleDuration` |
| 원점 규칙 상수 | steadyInterval 25ms, steadyCount 2, maxWait 250ms, maxStep 1/30초, sameFrameWindow 2ms. `package`이고 `start(rule:)`로 주입할 수 있어요 | `OriginRule.swift:8-37`, `PlaybackCoordinator.swift:16-21` |
| 판정 흐름 | `presented ⊇ required`가 된 첫 시각을 `allPresentedAt`으로 두고, 간격 ≤ 25ms면 steadyFrames를 늘리고 아니면 0으로 돌려요. 2번이거나 250ms가 지나면 running이에요 | `PulsePlayback.swift:247-291` |
| 기존 Fixture | Push · Zoom · Sheet · Tab · 조건부 삽입 · 대기 상한(60ms 간격) 6개예요. 33.3ms 열은 없어요 | `OriginRuleTests.swift:19-30` |
| maxStep 테스트 | 프레임이 끊기면 한 프레임에 최대 1/30초만 진행하는 것을 이미 고정해요 | `PulsePlaybackTests.swift:37-45` |
| 기존 관찰 | 저전력 모드에서도 간격 16~17ms. 30Hz는 재현 못 함. 데모에 `CADisableMinimumFrameDurationOnPhone`이 없어요 | `timeline-initial-playback-troubleshooting.md:92`, 01 스펙 `tech-spec.md:120,124` |
| 화면 위 계측 | Spike 화면이 별도 TimelineView로 `tap+NNNN  t=NNNN`을 그려요 | `SpikeScenarioViews.swift:277-287` |
| 데모 화면 등록 | `ContentView`의 link · `navigationDestination` · `DemoDestination` 세 곳에 case를 더해요. 폴더 동기화 그룹이라 새 파일은 pbxproj를 고치지 않아요 | `ContentView.swift:13-46,48-105,143-231`, `project.pbxproj:17-23` |
| Timeline 빌더 | `buildArray`가 없어 `for`를 못 써요. `Timeline(nodes:)`와 `TimelineNode.stagger`가 공개돼 있어요 | `Timeline.swift:27,31-46,87-89,98` |
| 01 스펙 이월 | 원점 상수 120Hz 수치, 250ms 상한 빈도, 50 Target 성능, CADisplayLink 단일 공급원 비교를 별도 스펙으로 넘겼어요 | 01 스펙 `tech-spec.md:84,107,301` |
| 01 스펙 확인 못 한 것 | ① date가 표시 시각인지 ② 같은 date를 받는지 ③ cadence ④ 30Hz 250ms ⑤ 다른 애니메이션 떨림 ⑥ 120Hz · 50 Target 비용 ⑦ 데모 120Hz ⑧ macOS | 01 스펙 `tech-spec.md:115-125` |
| 이미 얻은 수치 | 원점까지 실기기 Zoom 약 90ms, Sheet 115~118ms, Tab 61ms, 조건부 65ms, Replay 51~53ms | 01 스펙 `tech-spec.md:589-590` |
| 의존 규칙 | Sources에서 `CADisplayLink`, `Task.sleep` 등 금지. 계측은 Demo나 Tests에 둬요 | `check-core-imports.sh:8-25` |
| 데모 빌드 설정 | `GENERATE_INFOPLIST_FILE = YES`, 배포 대상 17, ProfileAction Release, `SWIFT_VERSION = 5.0` | `project.pbxproj:267,286,300,319`, `PulseDemo.xcscheme:54-55` |

## 근거 2. 웹 조사 (Apple 문서 · WWDC · 포럼, 2026-12-05)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| 1-a xctrace record | `--device`, `--template`, `--instrument`, `--time-limit`, `--output`, `--launch -- <번들ID>`(마지막 옵션). `--attach <이름>` 실패 사례가 있어요 | https://keith.github.io/xcode-man-pages/xctrace.1.html, https://github.com/kartoonstew/Rocraft-/issues/66 |
| 1-b Animation Hitches | 기록 모드가 Deferred로 고정되고, 실기기에서 "Failed starting ktrace session" 실패 보고가 있어요(Xcode 16.1 · iOS 18.1, GUI). 우회는 "Capture last n seconds"나 Immediate | https://developer.apple.com/forums/thread/769054 |
| 1-c export | `export --toc`로 목록을 보고 `--xpath`로 테이블을 내보내요. 시뮬레이터에는 hitch 테이블이 없고, export는 XML만 돼요 | man page, https://www.avanderlee.com/ai-development/xctrace-parse-xcode-instruments-traces-with-ai-agents/ (2026-11-30) |
| 1-d hitch 용어 | hitch 시간 비율 ms/s. commit hitch는 앱 메인 스레드, render hitch는 render server. 120Hz 간격 8.3ms | https://developer.apple.com/documentation/xcode/understanding-hitches-in-your-app |
| 1-e 무선 | GUI는 USB로 먼저 연결해 무선 프로파일링을 켜요. `xctrace record`의 무선 성공 근거는 없어요 | https://developer.apple.com/forums/thread/652221 |
| 2-b signpost | `.animationBegin` ~ `.end` 짝으로 hitch 지표가 나와요(iOS 14+). `XCTOSSignpostMetric`은 iOS 13+, `measure` 기본 5회 | https://developer.apple.com/videos/play/wwdc2020/10077/ |
| 2-c XCTHitchMetric | iOS 26.0+ | Apple XCTest 문서 |
| 3-a 저전력 · 프레임률 제한 | 둘 다 60Hz 상한이에요 | https://developer.apple.com/videos/play/wwdc2021/10147/ |
| 3-b 30Hz 힌트 | `preferredFrameRateRange` 30/30/30. 강제는 못 하고 30 · 60Hz를 우선 처리한다는 문장이 있어요 | https://developer.apple.com/documentation/quartzcore/optimizing-iphone-and-ipad-apps-to-support-promotion-displays |
| 3-c 120Hz 키 | `CADisableMinimumFrameDurationOnPhone`이 `true`가 아니면 iPhone은 60Hz를 넘지 않아요. 켜도 90Hz로 돈 사례가 있어요 | 같은 문서, https://developer.apple.com/forums/thread/761616 |
| 3-d TimelineView 간격 | `animation(minimumInterval:)`은 최소 간격일 뿐 화면 갱신률을 낮추지 못해요(추론) | SwiftUI `TimelineSchedule` 문서 |
| 4 TimelineView 비용 | 공식 설명이 없어요. body를 가볍게, 의존성을 좁게 하라는 일반 지침뿐이에요 | https://developer.apple.com/videos/play/wwdc2023/10160/, https://developer.apple.com/videos/play/wwdc2025/306/ |
| 5 SwiftUI instrument | CLI 공식 문서가 없고, 기본 설정에서 데이터 0건이라는 보고가 있어요(Xcode 26.2) | https://developer.apple.com/forums/thread/812557 |
| xctrace 서브커맨드 | `toc` · `show` · `triage`는 Xcode 27.2에서 추가됐어요 | https://www.avanderlee.com/ai-development/xctrace-parse-xcode-instruments-traces-with-ai-agents/ |
| hitch 등급 기준 | WWDC20은 5ms/s 미만 양호, Xcode Organizer 문서는 10 이하 양호예요 | WWDC20 10077, understanding-hitches 문서 |

## 근거 3. 메인 실행 (맥 M1 · Xcode 27.0, 2026-12-05)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| xctrace | `xcrun xctrace version` → `xctrace version 27.0 (27A266a)`. `list templates`에 Animation Hitches · Time Profiler · SwiftUI · CPU Profiler · System Trace가 있어요 | 명령 출력 |
| 기기 상태 | `xcrun xctrace list devices` → `== Devices Offline ==` 아래 `i (26.3) (00008130-00090C281A38001C)`. `xcrun devicectl list devices` → `available (paired) iPhone 15 Pro Max`. Wi-Fi로 `devicectl device install app` · `process launch` 종료 코드 0 | 명령 출력 |
| 맥 벤치 | `swift test -c release -Xswiftc -enable-testing --filter ZZPerfProbeTmp`(임시 파일, 잰 뒤 삭제). N Target을 `stagger(interval: 0.03)`로 묶고 Target마다 `Motion(.opacity, .translateY, easing:)` 하나. 120프레임 동안 프레임마다 N번 부른 평균 | 명령 출력 |
| spring.basic | N=10: settle 0.207ms · sample 0.019ms / N=50: settle 5.72ms · sample 0.038ms | 명령 출력 |
| spring.medium | N=10: 0.0079ms · 0.0023ms / N=50: 0.193ms · 0.0057ms | 명령 출력 |
| bezier.out | N=10: 0.0042ms · 0.0020ms / N=50: 0.102ms · 0.0052ms | 명령 출력 |

기기 i(iPhone 15 Pro Max · iOS 26.3) 측정이에요. 명령은 `xcodebuild … -configuration Release -destination 'id=<UDID>' -allowProvisioningUpdates build`, `xcrun devicectl device install app`, `xcrun devicectl device process launch --console --terminate-existing --device <UDID> com.indextrown.PulseDemo -- -perf-autorun [-perf-120hz | -perf-30hz] [-perf-runs N]`이에요. 콘솔의 `PERF` 줄을 모았어요(2026-12-05).

| 조건 | 결과 | 근거 |
| --- | --- | --- |
| 키 없음 · 힌트 없음, 칸마다 5회 | 평균 16.4~16.7ms, 최대 16.7ms(2회 25.0ms), 25ms 초과 0 / 30회. 프레임 수 N=10 spring.basic 64 · spring.medium 49 · bezier.out 38, N=50 134~136 · 120~121 · 108~109 | 콘솔 `PERF` 30줄 |
| 키 있음 · 힌트 없음, 칸마다 5회 | 평균 16.4~17.2ms, 최대 16.7ms(3회 25.0ms), 25ms 초과 0 / 30회 | 콘솔 `PERF` 30줄 |
| 키 있음 · 저전력 · 화면 최대 | `PERF START runs=1 힌트=힌트 없음 저전력=끔 화면최대=120Hz`, 평균 16.4~16.7ms | 콘솔 |
| 키 있음 · 120Hz 힌트 | 측정 화면 평균 16.2~16.6ms, `PERF DONE 힌트 링크 평균=8.36ms` | 콘솔 |
| 키 있음 · 30Hz 힌트 | 측정 화면 평균 16.4~16.7ms(1회 최대 33.3ms · 25ms 초과 1), `PERF DONE 힌트 링크 평균=33.32ms` | 콘솔 |
| 원점까지 | N=10 26~36ms, N=50 10~36ms | 콘솔 |
| 키 넣는 방법 | `INFOPLIST_KEY_CADisableMinimumFrameDurationOnPhone = YES` 뒤 `PlistBuddy -c "Print :CADisableMinimumFrameDurationOnPhone" …/PulseDemo.app/Info.plist` → `Does Not Exist`(종료 코드 1). `INFOPLIST_FILE = "PulseDemo-Info.plist"` 뒤 `true`(종료 코드 0) | 명령 출력 |

## 진행과 이력

### 진행 기록

- 2026-12-05: 조사 2건을 띄웠어요. 코드 조사(gp-research-code · sonnet · high)와 웹 조사(gp-research-web · sonnet · high, iPhone 측정 도구와 화면 갱신률 제약이 계획을 바꿀 수 있어서)예요. 다른 앱 조사는 띄우지 않았어요(기준 앱 없음, 찾아본 말: 성능 측정, Pulse Inspector).
- 2026-12-05: 메인이 xctrace · 기기 상태를 확인하고 맥 벤치를 돌렸어요(근거 3).
- 2026-12-05: 계획(gp-plan · opus · high)을 세웠어요.
- 2026-12-05: 검토(gp-review · opus · high) 판정은 `어긋남 10 · 애매 8 · 대조 못 함 6`이에요.
- 2026-12-05: 검토: 어긋남 10건 중 10건 반영. signpost 끝을 `.end`로, CPU를 R6에 넣음, `context.date` 확인 못 한 것 추가, 웹 알려진 문제와 01 스펙 행 배분, 검증 명령 출처, 배수 24~28, D-2 근거, Fixture 줄 `:19-30`, D-7 추가, 기기 이름 i. 애매 8건 중 6건을 반영했어요(R4에서 maxStep 제외, 빌더 · 호출처 · Spring 테스트 파일 확인, D-1 이유, 60Hz 방법, R9 duration 범위). 특성 테스트의 검사 먼저와 임시 벤치 완료 조건은 질문(Q5)과 단계 문장으로 남겼어요.
- 2026-12-05: md · html을 만들고 `check-spec` 종료 코드 0을 봤어요. 헤드리스 Chrome 스크린샷으로 카드 4장이 2×2로 보이는 것을 확인했고, 카드 ③ 기준 줄 잘림과 아키텍처 그림 왼쪽 라벨 잘림 · 겹침을 고쳤어요(라벨 줄이기, `progress · settleLength`를 SpringCurve 상자로 옮김).

- 2026-12-05: 사용자가 승인했어요(Q1~Q7 추천 채택). `perf/measurement` 브랜치에서 1단계(30Hz Fixture), 2단계(측정 화면 · 자동 측정), 3단계(120Hz 키)를 했어요.
- 2026-12-05: 3단계에서 키를 켜도 측정 화면 간격이 16.7ms였어요. 저전력 끔 · 화면 최대 120Hz를 확인하고, 120Hz · 30Hz 힌트 CADisplayLink는 요청한 간격(8.36ms · 33.32ms)을 받는데 `TimelineView(.animation)`만 16.7ms인 것을 봤어요. 사용자가 완료 조건 변경(D-10)과 별도 기획(D-11)을 정했어요.
- 2026-12-06: 사용자가 "헤르즈 관련은 패스, 더할 거 파악해 기획만"이라고 해서 구현을 멈췄어요(D-12). 잠정 판정: 60Hz에서 N=50도 25ms 초과 간격 0 / 30회라 Q4 앱 안 기준 안이에요. hitch 시간 비율 · CPU는 재지 않았어요. 남은 일은 Q8~Q10으로 물어요.
- 2026-12-06: 1~3단계를 `perf/measurement`에 커밋 · 푸시했어요(`94c08b9`, `e93e5e9`). 사용자가 빌더 제어문 · 성능 개선을 0.4.0 출시로 묶어 전체 승인했어요. Q8~Q10에 답을 적고, 남은 일을 04 스펙으로 옮겨 이 스펙을 닫았어요(D-13).

### 구현 기록 (`c845417` 위 커밋 전 변경, 2026-12-06)

![성능 측정 구현 아키텍처](images/performance-measurement-arch.svg)

```text
범례: + 추가   ~ 변경   - 삭제   (그대로) 바꾸지 않고 씀   지운 멤버는 [-…-]

데모 앱                 ~ ContentView  path로 -perf-autorun 때 측정 화면 바로 열기 · DemoDestination.performanceMeasurement
                        + PerformanceMeasurementView  MeasurementRow × N · stagger 0.03 · 자동 측정 runMatrix
                        + FrameProbe · FrameProbeView  간격 · 25ms 초과 · 원점까지 · signpost · NSLog PERF
                        + FrameRateHint  CADisplayLink 30 · 120Hz 힌트 · 링크 평균 간격
                        + PulseDemo-Info.plist  CADisableMinimumFrameDurationOnPhone
                        ~ project.pbxproj  INFOPLIST_FILE = PulseDemo-Info.plist (Debug · Release)
Pulse (SwiftUI 어댑터)  (그대로) PulseTarget  이름 Target perf-row-i · .hidden
PulseCore Playback      (그대로) PulsePlayback  state · play(completion:)
테스트                  ~ OriginRuleTests  30Hz Fixture 원점 266_667

흐름: ContentView → PerformanceMeasurementView(이동), PerformanceMeasurementView → PulseTarget(pulseTarget × N), FrameProbe · FrameProbeView → PulsePlayback(state), OriginRuleTests → PulsePlayback(33.3ms 프레임 열)
```

| 레이어 | 추가 | 변경 | 삭제 |
| --- | --- | --- | --- |
| 데모 앱 | `Demo/PulseDemo/PulseDemo/View/PerformanceMeasurementView.swift`, `Demo/PulseDemo/PulseDemo-Info.plist` | `Demo/PulseDemo/PulseDemo/App/ContentView.swift`, `Demo/PulseDemo/PulseDemo.xcodeproj/project.pbxproj` | 없음 |
| 테스트 | 없음 | `Tests/PulseCoreTests/OriginRuleTests.swift` | 없음 |
| Pulse (SwiftUI 어댑터) · PulseCore | 바뀌지 않음 | 바뀌지 않음 | 바뀌지 않음 |

계획 밖 변경:

| 파일 | 이유 | 결정 번호 |
| --- | --- | --- |
| `Demo/PulseDemo/PulseDemo-Info.plist` | 생성 Info 설정(`INFOPLIST_KEY_`)으로는 120Hz 키가 앱에 들어가지 않았어요 | D-9 |

- 바꾸지 않고 쓴 타입: `Timeline(nodes:)`, `TimelineNode.stagger`, `Pulse(target: TargetID, motions:)`, `PulseTarget(_:_:)`, `PulsePlayback.state` · `play(completion:)`.
- 연동한 것: 없음(데모 · 테스트만).
- 검증: `swift build` 종료 코드 0, `swift test` 종료 코드 0(120 tests), `sh Scripts/check-core-imports.sh` 종료 코드 0, 데모 시뮬레이터 Release `xcodebuild` 종료 코드 0, 데모 기기 Release `xcodebuild` 종료 코드 0, `build-docs.sh` 하지 않음(문서 카탈로그 변경 없음).
- 범위에서 뺀 것: 120Hz로 그리기 · 30Hz 재현(D-11), 4단계 xctrace 이후(D-12).
- 안과 달라진 점: 30Hz 토글을 힌트 없음 · 30Hz · 120Hz Picker로 바꿨어요(D-11 실험). 자동 측정을 더했어요(D-8). 3단계 키를 별도 Info.plist로 넣었어요(D-9).

### 버전 히스토리

| 날짜 | 내용 |
| --- | --- |
| 2026-12-05 | 처음 작성(조사 · 계획 · 검토 반영) |
| 2026-12-06 | 1~3단계 구현 기록, 기기 측정 결과, D-8~D-12, Q8~Q10 추가. 3단계 완료 조건을 D-10으로 바꿈(사용자) |
| 2026-12-06 | Q8~Q10 답, D-13 추가, 남은 단계를 04로 옮기고 닫음, D-5 · D-6 대체 표시 |
