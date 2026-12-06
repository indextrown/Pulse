# Pulse 0.4.0 출시: 빌더 제어문과 재생 준비 계산

- 프로젝트: Pulse (Swift Package · iOS 17 · macOS 14 · Swift 6)
- 브랜치: `release/0.4.0` (`perf/measurement` `e93e5e9`에서 땀)
- 상태: 배포 완료 (단계 8/8, main `f82d337`, 태그 `0.4.0`, 2026-12-06)
- 작성일: 2026-12-06
- 출처: 사용자 요청(2026-12-06) "이것들 기획해서 0.4.0으로 출시준비하자 기획 완료후 아티팩트 커밋푸시하고,실제 구현하고 머지하고 릴리스까지해 전체 승인", 사용자 답(2026-12-06) deprecated 문법 "지우기 (추천)"
- 같은 내용: `tech-spec.html`, https://claude.ai/artifact/NXFQdqP11VGQRkCH3RB7oy

`Timeline { }`과 `Pulse { }` 안에서 쓰는 두 결과 빌더(TimelineBuilder · MotionBuilder)에 if · for · switch를 더해요. 재생이 끝났는지 보는 정착 시각과 Spring 곡선은 재생을 준비할 때 한 번만 계산해 저장해요. 0.3.0에서 예고한 deprecated `play(completion:)` 두 개를 지우고, 태그 `0.4.0`과 GitHub 릴리스까지 해요.

## 한눈에 보기: 빌더 제어문 · 프레임 비용 · 한 번 계산 · 릴리스 경계

`release/0.4.0` `e93e5e9` 기준이에요.

### ① 문제: 빌더 안에서 if · for가 컴파일되지 않아 목록을 `Timeline(nodes:)`로 써야 해요

![① 문제: 빌더 안에서 if · for가 컴파일되지 않아 목록을 Timeline(nodes:)로 써야 해요](images/overview-1.svg)

```text
지금 빌더 안에 쓰면
  for item in items { Pulse(...) }     컴파일 에러
  if showBadge { Pulse(...) }          컴파일 에러
buildOptional · buildEither · buildArray가 없어요
  TimelineBuilder  Timeline.swift:31-46
  MotionBuilder    Pulse.swift:65-104
그래서 측정 화면은 이렇게 우회해요
  Timeline(nodes: [.stagger(interval: 0.03, pulses)])
```

- 두 빌더에는 `buildExpression` · `buildBlock`만 있어요. MotionBuilder에는 반환형이 다른 `buildFinalResult` 두 개(`Pulse.swift:97`, `:102`)가 더 있어요.
- 목록을 차례로 띄우는 일이 가장 흔한 쓰임새인데, 데모 측정 화면도 `for`를 못 써 `Timeline(nodes:)`로 돌아갔어요(`PerformanceMeasurementView.swift:149`).
- 0.4.0에서는 두 빌더에 if · if-else · switch · for · `if #available`을 더해요. 0.3.0 문법은 그대로 컴파일돼요(R5).

### ② 원인: 프레임마다 Target 수만큼 모든 Segment를 다시 훑고 Spring 곡선을 새로 만들어요

![② 원인: 프레임마다 Target 수만큼 모든 Segment를 다시 훑고 Spring 곡선을 새로 만들어요](images/overview-2.svg)

```text
끝났는지 확인 (settle, 프레임당, 맥 M1)
  0.207ms   N=10 · spring.basic
  5.72ms    N=50 · 27.6배
값 계산 (sample, N=50)
  spring.basic   0.038ms
  spring.medium  0.0057ms
bounce 0인 quick · basic · small · slow는
곡선을 만들 때마다 0.001초씩 도는 루프를 다시 돌아요
```

- `settleDuration`은 캐시 없는 계산 프로퍼티예요(`MotionPlan+Sample.swift:11-22`). Target마다 프레임마다 `finishIfSettled()`가 불러 프레임당 비용이 N × 전체 Segment예요.
- 값 계산(`progress`)과 정착 길이(`settleLength`)는 부를 때마다 `SpringCurve`를 새로 만들어요(`:105`, `:119`). 만들 때마다 정착 시간을 다시 구해요.
- 수치는 근거 2의 맥 임시 벤치예요. 기기 i에서 60Hz · N=50은 프레임이 밀리지 않았어요(03 스펙 근거 3).

### ③ 구조: 재생 준비 때 한 번 계산해 `MotionPlan`과 `Segment`에 저장해요

![③ 구조: 재생 준비 때 한 번 계산해 MotionPlan과 Segment에 저장해요](images/overview-3.svg)

```text
재생 준비 때 한 번
  PlaybackPlanCompiler → MotionPlan.settleDuration
                       → Segment.springCurve
프레임마다
  finishIfSettled()    저장한 정착 시각을 읽어요
  progress(elapsed:)   저장한 곡선을 써요
기준: N=50 settle ≤ 고치기 전의 1/10, basic ≤ medium × 2
그려지는 값 · 끝나는 시각 · 공개 API는 그대로예요
```

- `MotionPlan.settleDuration`은 `let`이고 init에서 한 번 계산해요(D-3). 호출처(`PulsePlayback`, `MotionTrack`, `PulseTransition.length`)는 이름 그대로 저장값을 읽어요.
- `Segment.springCurve`는 Spring이면 곡선, Bezier면 nil이에요(D-4). `SpringCurve`의 정착 시간 계산은 바꾸지 않아 값이 그대로예요(R8).
- `PlaybackPlanCompiler.swift:170` · `:280`의 생성 인자는 그대로예요.

### ④ 경계: deprecated 두 개를 지우고 태그 `0.4.0`으로 릴리스해요. 갱신률과 xctrace는 다루지 않아요

![④ 경계: deprecated 두 개를 지우고 태그 0.4.0으로 릴리스해요. 갱신률과 xctrace는 다루지 않아요](images/overview-4.svg)

```text
지우는 문법
  Pulse.play(completion:)
  Timeline.play(completion:)
  대신 play().onCompletion { }
릴리스 순서
  PR → CI → squash 머지 → 태그 0.4.0 → GitHub 릴리스
안 해요
  120Hz로 그리기 · CADisplayLink 공급원 · Pulse Inspector · xctrace
```

- 사용자가 0.4.0에서 지우기로 정했어요(D-5). `PulseTarget.play { }`(MotionBuilder를 받는 다른 API)는 그대로예요.
- 릴리스 제목은 "0.4.0", 본문은 CHANGELOG 0.4.0 절이에요. 0.3.0 GitHub 릴리스와 같은 형식이에요(Q6).
- 화면 갱신률(120Hz로 그리기, 30Hz 재현)은 03 스펙에서 정한 대로 별도 기획이에요.

## 요약

두 빌더에 제어문을 더하고, 프레임마다 다시 하던 계산 두 가지를 재생 준비 때로 옮기고, deprecated 문법을 지워 0.4.0으로 내요. 사용자가 0.4.0 출시 하나로 묶어 요청해서 스펙도 하나로 둬요. 기획 승인과 구현 · 머지 · 릴리스 승인을 함께 받았어요(전체 승인).

### 범위

| 구분 | 내용 |
| --- | --- |
| 한다 | Timeline · serial · parallel · stagger 안과 MotionBuilder 자리(`Pulse { }` · `target.play { }` 등) 안의 if · if-else · switch · for · `if #available`(R1~R5) |
| 한다 | 정착 시각(`settleDuration`)을 재생 준비 때 한 번 계산해 저장(R6) |
| 한다 | Spring 곡선을 Segment마다 한 번만 만들어 저장(R7, R8) |
| 한다 | deprecated `Pulse.play(completion:)` · `Timeline.play(completion:)` 삭제와 데모 측정 화면 옮기기(R9) |
| 한다 | README · CHANGELOG 0.4.0, 한계 문서 `timeline-initial-playback-troubleshooting.md:92`, 03 스펙 닫기(R10, R11) |
| 한다 | 04 스펙 커밋 · 푸시 · 아티팩트, PR, CI, squash 머지, 태그 `0.4.0`, GitHub 릴리스(R12) |
| 안 한다 | 화면 갱신률(120Hz로 그리기 · 30Hz 재현), CADisplayLink 공급원, UIKit Renderer, Pulse Inspector, xctrace 기록 |
| 안 한다 | `SpringCurve`의 0.001초 루프를 닫힌 식으로 바꾸기(03 D-6 방식, D-4) |
| 안 한다 | 마이크로 벤치를 저장소에 남기기(03 Q5) |

"정해진 것"은 사용자가 이미 답하거나 정한 것(전체 승인, deprecated 지우기)과 저장소 관례(squash 머지, annotated 태그, CHANGELOG 형식)를 말해요.

### 남은 결정

없음. Q1~Q10은 전체 승인 때 추천을 채택했어요.

### 확인 못 한 것

| 무엇 | 왜 못 했나 | 영향 받는 곳 | 확인할 방법 |
| --- | --- | --- | --- |
| `buildLimitedAvailability` 없이 `if #available`이 되는지 | 실험 빌더에 이 메서드가 있었어요 | R4, Q1 | Q1대로 넣어서 영향 없음. 확인하지 않아요 |
| basic / medium sample 배수: 진단은 "약 10배", 벤치는 N=10 8.3배 · N=50 6.7배 | 진단은 반올림한 말이에요 | R7, 카드 ② | 스펙에는 벤치 수치를 써요 |
| `PulseTransition.length`가 재생 프레임 경로인지 | 03 R8 비고는 "아니다", 코드 조사는 "`body`에서 매번 읽힌다"예요 | D-3 | D-3이면 둘 다 저장값을 읽어 결과가 같아요 |

## 개념 정리

| 개념 | 한 줄 뜻 | 이 기능에서 왜 필요한가 | 자세한 곳 |
| --- | --- | --- | --- |
| 빌더 component | 빌더 메서드끼리 주고받는 값이에요. TimelineBuilder는 `[TimelineNode]`, MotionBuilder는 `[PulseStep]`이고 `buildBlock`이 `flatMap`으로 이어 붙여요 | 새 메서드도 같은 배열을 받고 돌려줘야 기존 선택이 바뀌지 않아요 | `Timeline.swift:44-46`, `Pulse.swift:92` |
| 제어문 build 메서드 | if → `buildOptional`, if-else · switch → `buildEither(first:)` · `buildEither(second:)`, for → `buildArray`, `if #available` → `buildLimitedAvailability` | R1~R4가 이 메서드로 컴파일돼요 | 근거 2 빌더 실험 |
| `buildFinalResult` 반환형 오버로드 | 같은 `[PulseStep]`에서 `PulseContent` 또는 `[Motion]`(Haptic 빠짐)을 돌려줘요. 받는 자리의 타입이 고르게 해요 | 제어문을 써도 두 결과 선택이 바뀌면 안 돼요 | `Pulse.swift:97`, `:102` |
| stagger 자리 | 자식 i의 시작 시각이 `interval × i`예요 | 거짓인 if는 자식이 아니라 자리를 차지하지 않아요(R2) | `PlaybackPlanCompiler.swift:254-255` |
| 정착 시각(`settleDuration`) | `duration`과 모든 Segment의 `start + settleLength` 중 가장 늦은 값이에요 | finished 판정과 동작 줄이기 끝값이에요. R6에서 저장해요 | `MotionPlan+Sample.swift:11-22` |
| 정착 시간(`settlingTime`) | 끝값과의 차이가 계속 0.001 아래 머무는 첫 시각이에요. 감쇠비 ≥ 1이면 0.001초 루프, < 1이면 로그 닫힌 식이에요 | spring.basic이 비싼 원인이에요. R7에서 한 번만 구해요 | `SpringCurve.swift:8-15`, `:76-89` |
| 임계 감쇠 Spring | bounce 0인 quick · basic · small · slow예요(감쇠비 1). medium 0.12, large 0.18 | 이 네 토큰만 루프 경로예요 | `Easing.swift:88-96` |
| 재생 준비 | `MotionPlan.compile`이 `PlaybackPlanCompiler`로 Segment와 Plan을 만드는 때예요 | R6 · R7의 "한 번 계산"을 여기에 둬요 | `MotionPlan.swift:64-68`, `PlaybackPlanCompiler.swift:170`, `:280` |

## 요구사항과 동작

| 번호 | 조건 | 결과 | 예외 · 비고 | 결정 |
| --- | --- | --- | --- | --- |
| R1 | `Timeline { }` · `serial` · `parallel` · `stagger(interval:)` 안에 `for x in xs { Pulse(...) }`를 쓰면 | 컴파일되고, 반복마다 나온 요소를 선언 순서대로 펼친 것과 같은 `nodes`가 돼요 | `where` · `enumerated()` · 반복 안의 묶음(`serial { }`)도 돼요. `Timeline(nodes:)`는 그대로예요 | D-1 |
| R2 | 같은 자리에 if · if-else · switch를 쓰면 | 참인 가지의 요소만 들어가고, 거짓인 if는 아무것도 넣지 않아요 | stagger 안에서 빠진 요소는 간격 자리도 차지하지 않아요 | D-1, D-2 |
| R3 | `Pulse { }` · `target.play { }` 등 MotionBuilder 자리에 if · if-else · switch · for를 쓰면 | Motion · AnimateTransition · AnimateEffect · Haptic이 선언 순서대로 `PulseContent`에 들어가요. `[Motion]`을 받는 자리에서는 지금처럼 Haptic이 빠져요 | `buildFinalResult` 두 개(`Pulse.swift:97`, `:102`)는 그대로예요. PulseCore 자리는 `Pulse.init(target:…motions:)`(`Pulse.swift:203-209`), 어댑터 자리는 `Pulse+SwiftUI.swift:46`, `PulseTarget+Play.swift:33`, `View+Pulse.swift:42` · `:74`, `Transition+Pulse.swift:41`이에요 | D-1 |
| R4 | 두 빌더 안에 `if #available(...) { } else { }`를 쓰면 | 컴파일되고 R2와 같이 동작해요 | `buildLimitedAvailability`를 둬요(Q1) | D-1, Q1 |
| R5 | 0.3.0 문법으로 쓴 기존 코드 | 소스를 고치지 않고 그대로 컴파일되고 동작해요 | 빌더를 직접 부르는 `TargetAPITests.swift:74-78`, `@MotionBuilder func build() -> [Motion]`(`HapticTests.swift:46`)도 포함해요 | D-1 |
| R6 | 재생 중 프레임마다 `finishIfSettled()`가 끝났는지 볼 때 | Segment를 다시 훑지 않고 재생 준비 때 저장한 정착 시각을 읽어요. 이징 3종 모두 N=50 settle 비용이 고치기 전의 1/10 이하예요 | 호출처는 `PulsePlayback.swift:239` · `:242` · `:288`이에요. `settledValues`(`:215`), `MotionTrack.swift:25` · `:39`, `Transition+Pulse.swift:70`도 같은 저장값을 읽어요 | D-3, D-8 |
| R7 | Spring Segment의 진행도 · 정착 길이를 구할 때 | `SpringCurve`를 매번 만들지 않고 Segment를 만들 때 한 번 만든 곡선을 써요. spring.basic의 sample 비용이 spring.medium의 2배 이하예요 | 고치기 전 basic / medium 배수는 N=10 8.3, N=50 6.7이에요 | D-4, Q4 |
| R8 | R6 · R7을 고친 뒤 같은 Plan을 샘플링하면 | 그려지는 값, 정착 시각, finished 되는 시각, 끝값이 고치기 전과 정확히 같아요 | `SpringCurve.settlingTime` 계산은 그대로예요. 공개 API도 그대로예요 | D-3, D-4 |
| R9 | 0.4.0에서 | `Pulse.play(completion:)`과 `Timeline.play(completion:)`이 없고 `play().onCompletion { }`을 써요 | 데모 `PerformanceMeasurementView.swift:149`의 트레일링 클로저 호출을 옮겨요. `PulseTarget.play { }`는 다른 API라 그대로예요 | D-5 |
| R10 | 0.4.0 문서 | README에 빌더 안 if · for 예가 있고 설치 버전이 0.4.0이에요(`:58`, `:66`). CHANGELOG에 `## 0.4.0 - 날짜` 절(추가 · 변경 · 삭제 · 0.3.0에서 옮기기)이 있어요 | 해요체예요. DocC 파일은 그대로 두고 새 메서드 doc comment만 써요 | D-6, D-9 |
| R11 | 03 스펙과 한계 문서를 맞출 때 | 03 Q8~Q10에 답을 적고 R8 · R9를 04로 옮긴다는 결정을 새 번호로 더해요. 한계 문서 `:92`를 03 측정 결과로 고쳐요 | 03의 기존 번호는 지우거나 다시 매기지 않아요 | D-7, Q3, Q10 |
| R12 | 기획이 끝나면 | 04 스펙 커밋 · 푸시 · 아티팩트 게시 → 구현 → PR → CI 통과 → squash 머지 → annotated 태그 `0.4.0`("Pulse 0.4.0") → GitHub 릴리스 순서로 해요 | PR에 `perf/measurement` 커밋 2개(94c08b9, e93e5e9)가 함께 들어가요 | Q5, Q6, Q9 |

## 구현 설계

![0.4.0 아키텍처 변경(안)](images/release-0-4-0-arch-plan.svg)

```text
범례 (안): + 추가   ~ 변경   - 삭제   (그대로) 바꾸지 않고 씀   지운 멤버는 [-…-]

Demo            ~ PerformanceMeasurementView  Timeline { stagger { for } } · play().onCompletion { }
SwiftUI 어댑터  ~ Pulse+SwiftUI  [-play(completion:)-]
                ~ Timeline+SwiftUI  [-play(completion:)-]
                (그대로) PulseTransition  length가 저장한 정착 시각을 읽음
Playback        (그대로) PulsePlayback  finishIfSettled · settledValues 코드 그대로
Compiler        (그대로) PlaybackPlanCompiler  생성 인자 그대로
                ~ MotionPlan  + let settleDuration (init에서 한 번)
                ~ MotionPlan.Segment  + let springCurve: SpringCurve?
Evaluator       ~ MotionPlan+Sample  저장한 곡선 사용 · static 정착 계산 · [-var settleDuration (계산 프로퍼티)-]
                (그대로) MotionTrack  settleDuration 이름 그대로
                (그대로) SpringCurve  settlingTime 루프 그대로
Description     ~ TimelineBuilder  + buildOptional · buildEither · + buildArray · buildLimitedAvailability
                ~ MotionBuilder  + 같은 4종 · buildFinalResult 2개 그대로
테스트          + TimelineBuilderControlFlowTests  for · if · switch · #available
                + MotionBuilderControlFlowTests  PulseContent · [Motion]
                + BuilderControlFlowCompileTests  import Pulse 컴파일
                + PlanPreparationTests  저장값 = 새로 계산한 값

흐름: PerformanceMeasurementView → Timeline+SwiftUI(play()), PulsePlayback → MotionPlan(settleDuration), MotionPlan.Segment → SpringCurve(한 번 생성), TimelineBuilderControlFlowTests → TimelineBuilder(검사), MotionPlan → MotionPlan.Segment(tracks)
```

### 레이어별로 둘 것

`release/0.4.0` `e93e5e9` 기준이에요.

| 레이어 | 추가 | 변경 | 그대로 씀 |
| --- | --- | --- | --- |
| Demo | 없음 | `PerformanceMeasurementView`(`:142-153`) 빌더 `for`(Q2) · `play().onCompletion` | 자동 측정 `-perf-autorun` |
| SwiftUI 어댑터 (`Sources/Pulse/SwiftUI`) | 없음 | `Pulse+SwiftUI.swift:76-88` · `Timeline+SwiftUI.swift:20-29`의 `play(completion:)` 삭제 | `play()` · `onCompletion`, `PulseTarget+Play`, `PulseTransition.length`(`Transition+Pulse.swift:68-71`), `SwiftUITargetRegistry.swift:54`(빈 Plan) |
| Playback | 없음 | 없음 | `PulsePlayback.finishIfSettled`(`:345-355`) · `settledValues`(`:211-217`)가 `plan.settleDuration`을 이름 그대로 읽어요 |
| Compiler | 없음 | `MotionPlan`(`MotionPlan.swift:7-46`) `let settleDuration` init 계산, `Segment`(`:9-24`) `let springCurve: SpringCurve?`와 같은 라벨 init | `PlaybackPlanCompiler`(`:170` · `:280` 인자 그대로) |
| Evaluator | 없음 | `MotionPlan+Sample.swift` 정착 시각 계산을 static 함수로(`:11-22`), `settleLength` · `progress`가 저장 곡선 사용(`:100-121`) | `SpringCurve`(값 · 루프 그대로), `MotionTrack`(`:25` · `:39`) |
| Description | 없음 | `TimelineBuilder`(`Timeline.swift:31-46`) · `MotionBuilder`(`Pulse.swift:65-104`)에 제어문 메서드 4종 | `buildExpression` · `buildBlock` · `buildFinalResult` |
| Preset | 없음 | 없음 | `AnimateEffect` · `AnimateTransition` |
| 테스트 | `TimelineBuilderControlFlowTests` · `MotionBuilderControlFlowTests` · `PlanPreparationTests`(PulseCoreTests), `BuilderControlFlowCompileTests`(PulseTests) | `PublicDSLCompileTests`에 README if · for 예(6단계) | `EvaluatorTests`, `SpringContractTests`, `PulsePlaybackTests`, `TargetAPITests:74-78`, `HapticTests:46` |

## 결정과 질문

### 결정

| 번호 | 결정 | 이유 | 정한 사람 · 날짜 | 반영한 곳 |
| --- | --- | --- | --- | --- |
| D-1 | component를 `[TimelineNode]` · `[PulseStep]` 배열 그대로 두고 `buildOptional(_: [X]?) -> [X]`(`?? []`), `buildEither(first:)` · `buildEither(second:)`(그대로 돌려줌), `buildArray(_: [[X]]) -> [X]`(`flatMap`), `buildLimitedAvailability`(그대로 돌려줌)를 두 빌더에 더해요 | (추천) 기존 `buildBlock` · `buildFinalResult`와 같은 component라 기존 선택이 바뀌지 않고, 실험에서 if · else · switch · for · `#available`이 모두 컴파일돼요. / 배열을 받는 `buildExpression`(`items.map { Pulse(...) }`): `for` 문법은 안 되고 오버로드만 늘어요. / 새 함수 `forEach(items) { }`: Swift 표준 문법이 아니라 배울 이름이 늘어요 | 기획 · 2026-12-06 | R1~R5, 2 · 3단계 |
| D-2 | 거짓인 if는 빈 배열이 되고 stagger에서 간격 자리를 차지하지 않아요 | (추천) 그 줄을 안 쓴 것과 같아 예측하기 쉬워요. / 빈 자리 유지: 빈 요소를 나타낼 노드 종류를 새로 만들어야 해요 | 기획 · 2026-12-06 | R2 |
| D-3 | `MotionPlan`에 `let settleDuration: Duration`을 두고 init에서 한 번 계산해요. 계산식은 `MotionPlan+Sample.swift`의 static 함수로 옮기고 계산 프로퍼티(`:11-22`)는 지워요 | (추천) 호출처 `PulsePlayback` · `MotionTrack` · `PulseTransition.length`가 이름 그대로 저장값을 읽고, `tracks` · `duration`이 `let`이라 값이 바뀌지 않아요. / `PulsePlayback.init` 캐시(03 D-5): 한 파일이지만 `MotionTrack` · Transition 경로는 계속 다시 계산해요. / 전역 메모: Swift 6에서 잠금이 필요해요. 03 D-5와 다른 선택이라 03에 새 결정으로 적어요 | 기획 · 2026-12-06 | R6, R8, 4단계 |
| D-4 | `MotionPlan.Segment`에 `let springCurve: SpringCurve?`(Bezier면 nil)를 두고, 같은 라벨의 `init(start:length:motion:declarationIndex:)`에서 한 번 만들어 `settleLength` · `progress`가 이 곡선을 써요 | (추천) 같은 함수로 계산해 값이 그대로이고 호출부 두 곳(`PlaybackPlanCompiler.swift:170`, `TimelineConflictValidatorTests.swift:88`)의 인자도 그대로예요. / 임계 감쇠를 닫힌 식으로(03 D-6): 0.001초 누적 루프와 같은 값을 내야 해 끝나는 시각이 흔들릴 수 있어요. / 전역 메모: 잠금이 필요해요. 03 D-6과 다른 선택이라 03의 같은 새 결정에 적어요 | 기획 · 2026-12-06 | R7, R8, 4단계 |
| D-5 | deprecated `play(completion:)` 두 개를 지워요 | 0.3.0 CHANGELOG가 "0.4.0에서 지워요"라고 예고했어요(`CHANGELOG.md:7`, `:32-39`) | 사용자 · 2026-12-06 | R9, 5단계 |
| D-6 | 문서는 README · CHANGELOG · 새 메서드 doc comment만 고치고 DocC 파일은 그대로 둬요 | (추천) DocC Topics가 빌더 타입 단위(`PulseCore.md:43`, `:54`)라 새 메서드는 build-docs로 확인돼요. / DocC 아티클 추가: README와 겹쳐요 | 기획 · 2026-12-06 | R10, 6단계 |
| D-7 | 03 스펙은 Q8 답 "네(xctrace 안 함, 04 Q10)", Q9 답 "네, 04 R6 · R7로", Q10 답 "커밋 · 푸시 됨(94c08b9 · e93e5e9), PR은 0.4.0 PR로 합침"을 적어요. 새 결정 "R8 · R9는 04로 옮기고 방식은 04 D-3 · D-4"를 03에 더해요. 2단계 signpost 확인과 4단계 xctrace · Time Profiler 항목은 "안 함", 5 · 6단계는 "04로 옮김", 7단계는 "04 6단계로 옮김"을 적고 상태를 "닫음"으로 바꿔요 | 번호를 지우지 않는 규칙을 지키면서 남은 일을 04 하나로 모아요 | 기획 · 2026-12-06 | R11, 1단계 |
| D-8 | 성능은 임시 벤치로 확인해요(03 Q5). 기준은 이징 3종 모두 N=50 settle 비용이 고치기 전(spring.basic 5.72 · spring.medium 0.193 · bezier.out 0.102ms)의 1/10 이하예요. 값이 그대로인지는 저장소 테스트로 고정해요 | 시간을 재는 테스트는 CI에서 흔들려요(03 Q5). 03 5단계의 "N=50 / N=10 배수 6 이하"는 이론값(5)과 차이가 작아 측정 흔들림에 걸릴 수 있어요. 03 5단계는 `PulsePlayback` 경로를 쟀고, 04는 D-3대로 `MotionPlan` 저장값을 재요 | 기획 · 2026-12-06 | R6, 4단계 |
| D-9 | 버전은 0.4.0(마이너)이에요 | CHANGELOG 머리가 "1.0 전에는 마이너 버전에서 공개 API가 바뀔 수 있어요"라고 적어요(`CHANGELOG.md:3`). 코드에 버전 상수는 없어요 | 기획 · 2026-12-06 | R10, R12 |

### 질문

| 번호 | 질문 | 추천 | 이유 | 답 |
| --- | --- | --- | --- | --- |
| Q1 | 두 빌더에 `buildLimitedAvailability`(받은 값을 그대로 돌려주는 함수)도 넣을까요? | 네 | 실험은 이 메서드를 둔 빌더에서 `if #available`을 확인했어요. 함수 하나라 부담이 작아요 | 승인 때 추천 채택 (2026-12-06) |
| Q2 | 데모 측정 화면(`PerformanceMeasurementView.swift:142-153`)을 `Timeline { stagger(interval: 0.03) { for … } }`로 바꿀까요? | 네 | R9 때문에 같은 줄(`:149`)을 어차피 고쳐요. CI의 데모 Release 빌드가 공개 문법 컴파일 검사도 겸해요 | 승인 때 추천 채택 (2026-12-06) |
| Q3 | 03 7단계의 한계 문서 수정(`timeline-initial-playback-troubleshooting.md:92`)을 0.4.0 PR에 넣을까요? | 네 | 03 Q10이 같은 PR에 넣자고 했고, 넣을 결과(30Hz 힌트로 못 만듦, Fixture 266.7ms, TimelineView 16.7ms)가 이미 나왔어요 | 승인 때 추천 채택 (2026-12-06) |
| Q4 | R7 기준을 "spring.basic의 sample 비용이 spring.medium의 2배 이하"로 할까요? | 네 | 곡선을 저장하면 변위 식만 차이 나고, bounce 0 식(exp · 곱)이 bounce 있는 식(exp · cos · sin)보다 가벼워요(`SpringCurve.swift:59-73`, 추론). 2배는 측정 흔들림 여유예요 | 승인 때 추천 채택 (2026-12-06) |
| Q5 | 머지 뒤 원격 `perf/measurement` 브랜치를 지울까요? | 네 | 두 커밋이 0.4.0 squash 커밋에 들어가고, 이 브랜치는 PR이 없어 `--delete-branch`로 지워지지 않아요 | 승인 때 추천 채택 (2026-12-06) |
| Q6 | GitHub 릴리스 제목을 "0.4.0", 본문을 CHANGELOG 0.4.0 절로 할까요? | 네 | 0.3.0 GitHub 릴리스가 제목 "0.3.0", 본문 CHANGELOG 0.3.0 절이에요(근거 2) | 승인 때 추천 채택 (2026-12-06) |
| Q7 | 데모 성능 측정 화면(94c08b9)은 CHANGELOG에 적지 않고 PR 본문에만 적을까요? | 네 | 0.3.0 CHANGELOG는 라이브러리 공개 문법만 다뤘어요(`CHANGELOG.md:5-45`) | 승인 때 추천 채택 (2026-12-06) |
| Q8 | 고친 뒤 머지 전에 기기에서 `-perf-autorun`으로 다시 잴까요? 기기가 안 보이면 확인 못 한 것으로 남기고 진행해요 | 네 | 03 R10 "개선했다면 기기에서 다시 재고". devicectl 명령 하나로 Wi-Fi로 재요 | 승인 때 추천 채택 (2026-12-06) |
| Q9 | 릴리스 뒤 04 스펙 최신화(태그 · 릴리스 링크)는 아티팩트에만 하고 저장소에는 다음 PR에서 넣을까요? | 네 | 관례가 PR · squash 머지라 main에 직접 푸시하지 않아요. 구현 기록까지는 머지 전에 PR에 넣어요 | 승인 때 추천 채택 (2026-12-06) |
| Q10 | 03 Q8(xctrace · Time Profiler 기록 안 함)을 이번 전체 승인에 포함된 것으로 볼까요? | 네 | 03 Q8은 답 전이었고, 이번 요청 범위가 xctrace를 다루지 않아요. 60Hz 앱 안 지표가 Q4 기준 안이에요(03 근거 3) | 승인 때 추천 채택 (2026-12-06) |

## 개발 체크리스트

검증 명령: `swift build` (`.github/workflows/ci.yml:24`), `swift test` (`ci.yml:26`), `sh Scripts/check-core-imports.sh` (`ci.yml:28`), `xcodebuild -project Demo/PulseDemo/PulseDemo.xcodeproj -scheme PulseDemo -configuration Release -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build -quiet` (`ci.yml:40-46`), `sh Scripts/build-docs.sh .build/docs-site Pulse` (`.github/workflows/docs.yml:26`). 임시 벤치 `swift test -c release -Xswiftc -enable-testing --filter ZZPerfProbeTmp`는 잴 때만 두고 지워요(03 Q5).

### 1. 기획 산출물과 03 스펙 정리 (R11, R12)

대상: `docs/04_release-0-4-0/`(tech-spec.md · html · images), `docs/03_performance-measurement/tech-spec.md` · html

건드리지 않을 것: Sources, Tests, Demo, README, CHANGELOG, 03 스펙의 기존 번호

완료 조건: 04 · 03 스펙 각각 `check-spec.mjs` 종료 코드 0, `git ls-remote --exit-code origin release/0.4.0` 종료 코드 0

- [x] 검사 먼저: 지금 `git ls-remote --exit-code origin release/0.4.0` 종료 코드 2(원격에 없음)를 봐요 — 확인: 실패 기록: 푸시 전 종료 코드 2, 푸시 뒤 종료 코드 0 (`d85159c`)
- [x] 03에 D-7 반영: Q8 · Q9 · Q10 답, 새 결정, 2 · 4단계 남은 항목 "안 함", 5 · 6 · 7단계 "04로 옮김", 상태 "닫음", 진행 기록 · 버전 히스토리 — 확인: 03에 새 결정 추가, 03 `check-spec.mjs` 종료 코드 0 (`d85159c`)
- [x] 04 아티팩트 게시, 머리 `같은 내용:`에 링크 — 확인: `publish_files` 성공, 04 `check-spec.mjs` 커밋 전 종료 코드 0, `d85159c` 뒤 2건 실패, `243312a`에서 종료 코드 0 (`d85159c`, `243312a`)
- [x] 커밋 "0.4.0 테크 스펙을 더한다 (04_release-0-4-0)" 후 `git push -u origin release/0.4.0` — 확인: `git push` 종료 코드 0 (`d85159c`)

### 2. Timeline 빌더 제어문 (R1, R2, R4)

대상: `Sources/PulseCore/Description/Timeline.swift`(TimelineBuilder `:31-46`), 새 `Tests/PulseCoreTests/TimelineBuilderControlFlowTests.swift`

건드리지 않을 것: `MotionBuilder`(`Pulse.swift`), Compiler, `Timeline(nodes:)`, 기존 테스트 파일

완료 조건: `swift test --filter TimelineBuilderControlFlowTests` 종료 코드 0, `swift test` 종료 코드 0

- [x] 검사 먼저: 최상위 · serial · parallel · stagger 안의 for(`where`, `enumerated()`), if 참 · 거짓, if-else, switch, `if #available` 테스트를 써요. 결과 `nodes`를 손으로 나열한 Timeline과 `==`로 비교해요(Timeline Hashable, `Timeline.swift:86`). stagger 안 거짓 if는 compile한 Plan의 Segment 시작 시각으로 봐요. 지금은 컴파일 에러(종료 코드 1)여야 해요 — 확인: 실패 기록: 고치기 전 `swift test --filter TimelineBuilderControlFlowTests` 종료 코드 1(`no exact matches in call to initializer`), 고친 뒤 종료 코드 0(7 tests) (`9212bf4`)
- [x] `buildOptional` · `buildEither(first:)` · `buildEither(second:)` · `buildArray` · `buildLimitedAvailability`를 doc comment와 함께 더해요(D-1) — 확인: `Timeline.swift` TimelineBuilder, `swift test` 종료 코드 0 (`9212bf4`)

### 3. Motion 빌더 제어문 (R3, R4, R5)

대상: `Sources/PulseCore/Description/Pulse.swift`(MotionBuilder `:65-104`), 새 `Tests/PulseCoreTests/MotionBuilderControlFlowTests.swift`, 새 `Tests/PulseTests/BuilderControlFlowCompileTests.swift`(`SwiftUIConventionTests.swift:1-50` 관례)

건드리지 않을 것: `buildFinalResult` 두 개(`:97`, `:102`) 시그니처, TimelineBuilder, 어댑터 Sources

완료 조건: `swift test --filter MotionBuilderControlFlowTests` 종료 코드 0, `swift test --filter BuilderControlFlowCompileTests` 종료 코드 0, `swift test` 종료 코드 0(`TargetAPITests.swift:74-78`, `HapticTests.swift:46` 포함)

- [x] 검사 먼저: `Pulse { if … { Motion } else { AnimateEffect.pop }; for … { Haptic } }`의 `PulseContent` steps 순서, `@MotionBuilder func build() -> [Motion]`에 if · for를 쓰면 Haptic이 빠지는지 테스트해요. PulseTests 컴파일 가드는 `card.play { if … { AnimateEffect.pop } }`, `.pulseOnAppear { for … }`, `Transition+Pulse.swift:41`의 `[Motion]` 빌더 자리예요. 지금은 컴파일 에러(종료 코드 1)여야 해요 — 확인: 실패 기록: 고치기 전 두 테스트 `swift test --filter` 종료 코드 1(`trailing closure passed to parameter of type '[Motion]'`, `closure containing control flow statement cannot be used with result builder 'MotionBuilder'`), 고친 뒤 `MotionBuilderControlFlowTests` 종료 코드 0(5 tests) · `BuilderControlFlowCompileTests` 종료 코드 0 (`9212bf4`)
- [x] 2단계와 같은 메서드 5개(component `[PulseStep]`)를 doc comment와 함께 더해요(D-1) — 확인: `Pulse.swift` MotionBuilder, `swift test` 종료 코드 0(`TargetAPITests` · `HapticTests` 포함) (`9212bf4`)

### 4. 재생 준비 때 한 번 계산 (R6, R7, R8)

대상: `Sources/PulseCore/Compiler/MotionPlan.swift`(`:7-46`), `Sources/PulseCore/Evaluator/MotionPlan+Sample.swift`(`:11-22`, `:100-121`), 새 `Tests/PulseCoreTests/PlanPreparationTests.swift`

건드리지 않을 것: `SpringCurve.swift`(루프 그대로), `PulsePlayback.swift`, `MotionTrack.swift`, `Transition+Pulse.swift`, `PlaybackPlanCompiler.swift:170` · `:280` 인자, `TimelineConflictValidatorTests.swift:88`, 공개 API

완료 조건: `swift test` 종료 코드 0, 임시 벤치 종료 코드 0이고 이징 3종 모두 N=50 settle 비용이 고치기 전의 1/10 이하, spring.basic sample이 spring.medium의 2배 이하(Q4), 임시 벤치 파일 삭제

- [x] 검사 먼저 (가): 임시 벤치로 고치기 전 수치를 다시 기록해요(근거 2의 수치와 같은 자리, 기준 밖) — 확인: 실패 기록: 고치기 전 임시 벤치 종료 코드 0, N=50 settle spring.basic 4.88 · spring.medium 0.20 · bezier.out 0.097ms, sample basic 0.0378 / medium 0.0057 = 6.6배(기준 밖). 고친 뒤 근거 2 (`9212bf4`)
- [x] 검사 먼저 (나): `PlanPreparationTests`를 써요. `segment.springCurve == SpringCurve(token, duration:)`(지금 컴파일 에러 종료 코드 1), Spring 토큰 6개 × duration(기본 · 0.2 · 0.5 · 1.0초)에서 `settleLength` · `progress(elapsed:)`가 새로 만든 곡선의 `settlingTime` · `value(at:)`와 `==`, `plan.settleDuration`이 Segment를 훑는 식과 같은지(빈 Plan, repeatsForever 포함) 봐요 — 확인: 실패 기록: 고치기 전 `swift test --filter PlanPreparationTests` 종료 코드 1(`value of type 'MotionPlan.Segment' has no member 'springCurve'`), 고친 뒤 종료 코드 0(3 tests) (`9212bf4`)
- [x] `Segment`에 `springCurve`와 같은 라벨 init을 두고 `settleLength` · `progress`가 이 곡선을 쓰게 해요(D-4) — 확인: `MotionPlan.swift` Segment init, 임시 벤치 종료 코드 0 · spring.basic sample 0.0048ms ≤ spring.medium 0.0051ms × 2 (`9212bf4`)
- [x] `MotionPlan`에 `let settleDuration`을 두고 init에서 계산해요. 계산 프로퍼티(`:11-22`)는 static 함수로 옮겨요(D-3) — 확인: 임시 벤치 N=50 settle 이징 3종 모두 0.0005ms(고치기 전의 1/10 이하), `swift test` 종료 코드 0, 임시 벤치 파일 삭제 (`9212bf4`)

### 5. deprecated 지우기와 측정 화면 (R9)

2단계(Timeline 빌더 `for`) 뒤에 해요.

대상: `Sources/Pulse/SwiftUI/Pulse+SwiftUI.swift`(`:76-88`), `Sources/Pulse/SwiftUI/Timeline+SwiftUI.swift`(`:20-29`), 데모 `PerformanceMeasurementView.swift`(`:142-153`)

건드리지 않을 것: `play()`, `onCompletion`, `PulseTarget.play { }`, README · CHANGELOG(6단계)

완료 조건: `git grep -n "play(completion:" -- Sources Tests Demo` 종료 코드 1, `swift build` 종료 코드 0, 데모 Release `xcodebuild` 종료 코드 0

- [x] 검사 먼저: 지금 `git grep -n "play(completion:" -- Sources Tests Demo` 종료 코드 0(`Pulse+SwiftUI.swift:86`, `Timeline+SwiftUI.swift:27`)을 봐요 — 확인: 실패 기록: 고치기 전 종료 코드 0(두 줄), 고친 뒤 종료 코드 1 (`9212bf4`)
- [x] 두 deprecated 함수를 지워요(D-5) — 확인: `swift build` 종료 코드 0 (`9212bf4`)
- [x] 측정 화면을 `Timeline { stagger(interval: 0.03) { for index in 0..<rowCount { Pulse(...) } } }.play().onCompletion { [probe] state in … }`로 바꿔요(Q2) — 확인: 데모 Release `xcodebuild` 종료 코드 0, 눈 확인 대신 기기 자동 측정 30회 모두 `finished`(7단계) (`9212bf4`)

### 6. 문서와 버전 (R10, R11)

대상: `README.md`(`:58`, `:66`, Motion Builder 절 `:236-246`, Timeline 문법 절 `:845-881`), `CHANGELOG.md`(맨 위 0.4.0 절), `docs/timeline-initial-playback-troubleshooting.md:92`, `Tests/PulseTests/PublicDSLCompileTests.swift`

건드리지 않을 것: Sources, DocC 파일(D-6), docs/01 · 02 · 03

완료 조건: `git grep -n "0\.3\.0" -- README.md` 종료 코드 1, `swift test --filter PublicDSLCompileTests` 종료 코드 0, `sh Scripts/build-docs.sh .build/docs-site Pulse` 종료 코드 0

- [x] 검사 먼저: 지금 `git grep -n "0\.3\.0" -- README.md` 종료 코드 0(`:58`, `:66`)을 봐요 — 확인: 실패 기록: 고치기 전 종료 코드 0(두 줄), 고친 뒤 종료 코드 1 (`9212bf4`)
- [x] README 설치 버전을 0.4.0으로, 빌더 안 if · for 예를 더하고 같은 예를 `PublicDSLCompileTests`에 넣어요 — 확인: `swift test --filter PublicDSLCompileTests` 종료 코드 0 (`9212bf4`)
- [x] CHANGELOG `## 0.4.0 - <릴리스 날짜>` 요약, `### 추가`(빌더 제어문), `### 변경`(성능, 공개 API 그대로), `### 삭제`(두 함수), `### 0.3.0에서 옮기기`를 해요체로 써요 — 확인: `CHANGELOG.md` 0.4.0 절, `build-docs.sh` 종료 코드 0 (`9212bf4`)
- [x] 한계 문서 `:92` 문장을 03 측정 결과로 고쳐요(Q3) — 확인: `timeline-initial-playback-troubleshooting.md:92`, `build-docs.sh` 종료 코드 0 (`9212bf4`)

### 7. 통합 확인 (R1, R2, R3, R4, R5, R6, R7, R8, R9, R10)

대상: 없음(확인만). 문제가 나오면 해당 단계 파일

건드리지 않을 것: 공개 API 추가 · 변경

완료 조건: 검증 명령 5개 모두 종료 코드 0

- [x] 검사 먼저: 해당 없음(실패 먼저 확인 안 함) — 확인: 실패 먼저 확인 안 함, 아래 검증 명령 5개 종료 코드 0 (`9212bf4`)
- [x] 검증 명령 5개를 돌려요 — 확인: `swift build` 종료 코드 0, `swift test` 종료 코드 0(PulseCore 135 · Pulse 56 tests), `check-core-imports.sh` 종료 코드 0, 데모 Release `xcodebuild` 종료 코드 0, `build-docs.sh` 종료 코드 0 (`9212bf4`)
- [x] 기기에서 `-perf-autorun`으로 N=50 · 이징 3종 25ms 초과 간격 0을 다시 봐요(Q8) — 확인: 기기 Release `xcodebuild` 종료 코드 0, `devicectl device install app` 종료 코드 0, `PERF` 30줄 모두 `finished` · 25ms 초과 0(근거 2) (`9212bf4`)
- [x] 04 스펙 구현 기록 · 아키텍처 그림을 최신화해요 — 확인: `images/release-0-4-0-arch.svg`, 04 `check-spec.mjs --base e93e5e9` 종료 코드 0 (`243312a`)

### 8. 릴리스 (R12)

대상: GitHub PR(`release/0.4.0` → main), 태그 `0.4.0`, GitHub 릴리스

건드리지 않을 것: 태그 0.1.0~0.3.0

완료 조건: `git ls-remote --exit-code --tags origin 0.4.0` 종료 코드 0, `gh release view 0.4.0` 종료 코드 0

- [x] 검사 먼저: 지금 `gh release view 0.4.0` 종료 코드 1을 봐요 — 확인: 실패 기록: 릴리스 전 `gh release view 0.4.0` 종료 코드 1 · `git ls-remote --exit-code --tags origin 0.4.0` 종료 코드 2, 릴리스 뒤 둘 다 종료 코드 0 (`f82d337`)
- [x] `gh pr create --base main`, 본문 해요체, `perf/measurement` 커밋 2개와 데모 측정 화면을 적어요(Q7) — 확인: `gh pr create` 종료 코드 0, https://github.com/indextrown/Pulse/pull/44
- [x] CI(ci.yml · docs.yml) 통과 뒤 `gh pr merge N --squash --delete-branch` — 확인: `gh pr checks 44 --watch` 종료 코드 0(Package build · test, Demo build, DocC build pass), `gh pr merge 44 --squash --delete-branch` → main `f82d337`
- [x] main에서 `git tag -a 0.4.0 -m "Pulse 0.4.0"`, `git push origin 0.4.0` — 확인: `git ls-remote --exit-code --tags origin 0.4.0` 종료 코드 0 (`f82d337`)
- [x] `gh release create 0.4.0 --title "0.4.0" --notes-file <CHANGELOG 0.4.0 절>`(Q6) — 확인: `gh release view 0.4.0` 종료 코드 0, https://github.com/indextrown/Pulse/releases/tag/0.4.0
- [x] docs.yml Pages 배포를 보고, `git push origin --delete perf/measurement`(Q5), 아티팩트 상태를 고쳐요(Q9) — 확인: main `f82d337`의 `gh run watch` Docs · CI 종료 코드 0, `git push origin --delete perf/measurement` 종료 코드 0, 아티팩트 갱신

## 근거 1. 이 저장소 코드 조사 (`release/0.4.0` e93e5e9, 2026-12-06)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| TimelineBuilder | `buildExpression` 두 개(Pulse → `[.pulse]`, TimelineNode → `[node]`), `buildBlock(_: [TimelineNode]...)` `flatMap`. `buildFinalResult` · 배열 · 옵셔널 `buildExpression`은 없어요 | `Timeline.swift:34`, `:39`, `:44-46` |
| TimelineBuilder 쓰는 곳 | `serial` · `parallel` · `stagger(interval:)`의 `@TimelineBuilder` 인자, `Timeline.init(@TimelineBuilder content:)`. `Timeline(nodes:)`는 별도예요 | `Timeline.swift:53-55`, `:63-65`, `:75-78`, `:91-95`, `:98` |
| MotionBuilder | `buildExpression` 네 개(Motion · AnimateTransition · AnimateEffect · Haptic → `[PulseStep]`), `buildBlock`, 반환형 `buildFinalResult` 두 개(`PulseContent`, `[Motion]`) | `Pulse.swift:68`, `:73-74`, `:80-81`, `:87`, `:92`, `:97`, `:102` |
| MotionBuilder 쓰는 곳 | `PulseContent`: `Pulse+SwiftUI.swift:46`, `PulseTarget+Play.swift:33`, `View+Pulse.swift:42`, `:74`. `[Motion]`: `Transition+Pulse.swift:41`. 테스트 `HapticTests.swift:46`, `TargetAPITests.swift:74-78`(직접 호출) | 코드 조사 |
| 충돌 판단 | component가 모두 배열이고 배열 · 옵셔널 `buildExpression`이 없어 새 메서드와 시그니처가 겹치지 않아요(정적 추정). Sources · Tests에 제어문 build 메서드 사용이 없어요 | 코드 조사 |
| `settleDuration` | 캐시 없는 계산 프로퍼티. `duration`에서 시작해 모든 Segment의 `start + settleLength` 최댓값 | `MotionPlan+Sample.swift:11-22` |
| 프레임 경로 | `finishIfSettled()`가 `guard !plan.repeatsForever` 뒤 매번 `plan.settleDuration`을 불러요. 호출 `:239`, `:242`, `:288`. `settledValues`는 Target별 캐시가 있어요 | `PulsePlayback.swift:132`, `:211-217`, `:345-355` |
| 다른 호출처 | `MotionTrack.swift:25`, `:39`, `Transition+Pulse.swift:68-71`(`body`에서 매번 읽힘), `SwiftUITargetRegistry.swift:54`(빈 Plan) | 코드 조사 |
| `MotionPlan` | `package struct MotionPlan: Sendable, Equatable`. `let tracks`, `let duration`, `var hapticEvents`, `let repeatsForever`. init 하나, 호출처 `PlaybackPlanCompiler.swift:280`, `SwiftUITargetRegistry.swift:54` | `MotionPlan.swift:7`, `:27-46` |
| `Segment` | `Sendable, Equatable`. `let start`, `length`, `motion`, `declarationIndex`. memberwise init, 호출처 `PlaybackPlanCompiler.swift:170-175`, `TimelineConflictValidatorTests.swift:88-93` | `MotionPlan.swift:9-24` |
| `SpringCurve` | `package struct SpringCurve: Sendable, Hashable`. init마다 `settlingTime`을 구해요. 감쇠비 ≥ 1이면 0.001초 while 루프 | `SpringCurve.swift:7-18`, `:23-41`, `:76-89` |
| `SpringCurve` 생성처 | `settleLength`(`:105`)와 `progress(elapsed:)`(`:119`)가 부를 때마다 만들어요 | `MotionPlan+Sample.swift:100-121` |
| Spring 토큰 | bounce: quick · basic · small · slow 0, medium 0.12, large 0.18. 기본 duration: quick 0.25, basic 0.50, small 0.38, medium 0.35, large 0.55, slow 1.10 | `Easing.swift:71-96` |
| 값 테스트 | `EvaluatorTests`(Spring 정착 · 보간 · 잔여 진동), `SpringContractTests`(SwiftUI Spring과 1e-3), `PulsePlaybackTests:90`(settleDuration에 닿으면 finished), `MotionTrackTests` | 코드 조사 |
| deprecated | `Pulse+SwiftUI.swift:83` · `:86`, `Timeline+SwiftUI.swift:24` · `:27`. 쓰는 곳은 데모 `PerformanceMeasurementView.swift:149`뿐이에요 | `git grep` |
| CHANGELOG · 버전 | `## 0.3.0 - 2026-12-05` 아래 요약 · 추가 · 변경 · 삭제 · Deprecated · 0.2.0에서 옮기기. README `:58`, `:66`이 0.3.0. 태그는 annotated `0.3.0`("Pulse 0.3.0"), v 없음 | `CHANGELOG.md:1-45`, `git tag -n` |
| CI | ci.yml은 main push · pull_request에서 build · test · check-core-imports · 데모 xcodebuild. docs.yml은 build-docs, main push일 때만 Pages 배포 | `ci.yml:24`, `:26`, `:28`, `:40-46`, `docs.yml:26` |

## 근거 2. 메인 실행 (맥 M1 · Xcode 27.0, 2026-12-05 ~ 2026-12-06)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| 빌더 실험 | `swiftc -swift-version 6`(Swift 6.4)로 component를 배열로 두고 `buildOptional` · `buildEither` · `buildArray` · `buildLimitedAvailability`를 둔 독립 빌더에서 for(`where` · `enumerated`), if, if-else, switch, `if #available`이 모두 컴파일됐어요. 출력 `[start, [a,b,c], if-true, else, three, now, b, 1, c, 2]`, 종료 코드 0 | 명령 출력 |
| 맥 벤치 | `swift test -c release -Xswiftc -enable-testing --filter ZZPerfProbeTmp`(임시 파일, 잰 뒤 삭제). N Target을 `stagger(interval: 0.03)`로 묶고 120프레임 동안 프레임마다 N번 부른 평균 | 03 스펙 근거 3 |
| spring.basic | N=10: settle 0.207ms · sample 0.019ms / N=50: settle 5.72ms · sample 0.038ms. settle 배수 27.6 | 명령 출력 |
| spring.medium | N=10: 0.0079ms · 0.0023ms / N=50: 0.193ms · 0.0057ms. settle 배수 24.4 | 명령 출력 |
| bezier.out | N=10: 0.0042ms · 0.0020ms / N=50: 0.102ms · 0.0052ms. settle 배수 24.3 | 명령 출력 |
| basic / medium sample 배수 | N=10 8.3, N=50 6.7 | 위 수치로 계산 |
| 기기 i | iPhone 15 Pro Max · iOS 26.3, 60Hz에서 N=50 · 이징 3종 30회 모두 25ms 초과 간격 0 | 03 스펙 근거 3 |
| 0.3.0 GitHub 릴리스 | `gh release view 0.3.0` → 제목 "0.3.0", 본문 CHANGELOG 0.3.0 절 | 명령 출력 |
| 원격 브랜치 | `git ls-remote --exit-code origin release/0.4.0` 종료 코드 2 | 명령 출력 |
| 고치기 전 다시 잼(4단계) | 같은 임시 벤치(`Motion(properties: [.opacity, .translateY])`, 프레임 120 × 5회 중 뒤 4회 평균). N=10 settle basic 0.195 · medium 0.0075 · bezier 0.0042ms, N=50 settle 4.88 · 0.20 · 0.097ms, N=50 sample 0.0378 · 0.0057 · 0.0051ms | 명령 출력 (2026-12-06) |
| 고친 뒤(4단계) | N=10 settle 세 이징 0.0001ms, N=50 settle 0.0005ms. sample N=10 0.0018 · 0.0018 · 0.0019ms, N=50 basic 0.0048 · medium 0.0051 · bezier 0.0055ms | 명령 출력 (2026-12-06) |
| 고친 뒤 기기 i(7단계) | `-perf-autorun` 칸마다 5회, 30회 모두 `finished`, 평균 16.4~16.7ms, 최대 16.7ms(1회 25.0ms), 25ms 초과 0 / 30. 프레임 수 N=10 64 · 49 · 38, N=50 135~136 · 120~121 · 109~110(고치기 전과 같음). 원점까지 N=10 25.8~34.8ms, N=50 11.3~28.5ms | 콘솔 `PERF` 30줄 (2026-12-06) |

## 진행과 이력

### 진행 기록

- 2026-12-06: 조사: 이 저장소(gp-research-code · sonnet · high) / 웹 건너뜀(빌더 · 성능 모두 저장소 코드와 로컬 실험으로 확인돼요) / 다른 앱 안 띄움(찾아본 말: result builder, buildArray).
- 2026-12-06: 메인이 빌더 제어문 실험, finishIfSettled 호출처, deprecated 사용처, 0.3.0 릴리스 형식을 확인했어요(근거 2).
- 2026-12-06: 계획(gp-plan · opus · high)을 세웠어요.
- 2026-12-06: 검토(gp-review · opus · high) 판정은 `어긋남 5 · 애매 9`예요.
- 2026-12-06: 검토: 어긋남 5건 중 5건 반영. 검증 명령 출처 줄(`ci.yml:24` 등), Timeline Hashable 줄(`:86`), `SwiftUITargetRegistry.swift:54`를 SwiftUI 어댑터 행으로, slug `04_release-0-4-0`, 03 정리 범위(7단계 이동, signpost · xctrace "안 함", Q10). 애매 9건 중 9건을 반영했어요(5단계 선행 조건, 스펙 하나인 이유, settle 기준 1/10, "정해진 것" 뜻, 벤치 원수치 근거 2, `AnimateEffect.pop`, README 예 컴파일 검사, 확인 못 한 것 정리, Q6 형식).
- 2026-12-06: md · html을 만들고 `check-spec` 종료 코드 0을 봤어요. 헤드리스 Chrome 스크린샷으로 카드 4장이 2×2로 보이는 것을 확인했어요. 사용자 전체 승인으로 Q1~Q10 추천을 채택하고 구현을 시작했어요.
- 2026-12-06: 1단계 커밋 `d85159c`를 푸시했어요. 커밋 뒤 04 `check-spec`이 구현 기록 없음 · 03 결정 번호를 04에서 부른 것 두 건으로 실패한 것을 발견해 이 최신화에서 고쳤어요.
- 2026-12-06: 2~7단계를 `9212bf4`로 커밋했어요. 단계마다 검사를 먼저 돌려 실패(종료 코드 1)를 본 뒤 구현했고, 검증 명령 5개와 기기 자동 측정을 다시 돌렸어요.
- 2026-12-06: PR 전 검토(gp-review · opus · high) 판정은 `어긋남 4 · 애매 6 · 대조 못 함 1`이에요. 어긋남 4건 중 4건 반영(1 · 7단계 `[x]` 커밋, 확인 못 한 것 5행, 03 D-5 · D-6 대체 표시). 애매 6건 중 3건 반영(구현 기록 범위, R3에 PulseCore `Pulse.init` 자리, 방어 코드 결정 번호 없음 이유). 문서 파일 상자는 파일 표로 갈음하고, 5.72 · 4.88ms 두 기준 수치는 근거 2에 둘 다 남기고, README 줄 범위는 절 범위라 그대로 둬요.

- 2026-12-06: PR #44를 열고 CI 통과 뒤 squash 머지했어요(main `f82d337`). 태그 `0.4.0`("Pulse 0.4.0")과 GitHub 릴리스 0.4.0을 만들고, main Docs · CI 실행이 성공했어요. 원격 `perf/measurement`를 지웠어요. 이 기록은 Q9대로 아티팩트에 먼저 반영하고 저장소에는 다음 PR에서 넣어요.
### 구현 기록 (`e93e5e9`..`243312a`, 2026-12-06)

![0.4.0 구현 아키텍처](images/release-0-4-0-arch.svg)

```text
범례: + 추가   ~ 변경   - 삭제   (그대로) 바꾸지 않고 씀   지운 멤버는 [-…-]

Demo            ~ PerformanceMeasurementView  Timeline { stagger { for } } · play().onCompletion { }
SwiftUI 어댑터  ~ Pulse+SwiftUI  [-play(completion:)-]
                ~ Timeline+SwiftUI  [-play(completion:)-]
                (그대로) PulseTransition  length가 저장한 정착 시각을 읽음
Playback        (그대로) PulsePlayback  finishIfSettled · settledValues 코드 그대로
Compiler        (그대로) PlaybackPlanCompiler  생성 인자 그대로
                ~ MotionPlan  + let settleDuration (init에서 한 번)
                ~ MotionPlan.Segment  + let springCurve: SpringCurve?
Evaluator       ~ MotionPlan+Sample  저장한 곡선 사용 · static 정착 계산 · [-var settleDuration (계산 프로퍼티)-]
                (그대로) MotionTrack  settleDuration 이름 그대로
                (그대로) SpringCurve  settlingTime 루프 그대로
Description     ~ TimelineBuilder  + buildOptional · buildEither · + buildArray · buildLimitedAvailability
                ~ MotionBuilder  + 같은 4종 · buildFinalResult 2개 그대로
테스트          + TimelineBuilderControlFlowTests  for · if · switch · #available
                + MotionBuilderControlFlowTests  PulseContent · [Motion]
                + BuilderControlFlowCompileTests  import Pulse 컴파일
                + PlanPreparationTests  저장값 = 새로 계산한 값
                ~ PublicDSLCompileTests  README if · for 예문

흐름: PerformanceMeasurementView → Timeline+SwiftUI(play()), PulsePlayback → MotionPlan(settleDuration), MotionPlan.Segment → SpringCurve(한 번 생성), TimelineBuilderControlFlowTests → TimelineBuilder(검사), MotionPlan → MotionPlan.Segment(tracks)
```

| 레이어 | 추가 | 변경 | 삭제 |
| --- | --- | --- | --- |
| Demo | 없음 | `Demo/PulseDemo/PulseDemo/View/PerformanceMeasurementView.swift` | 없음 |
| SwiftUI 어댑터 | 없음 | `Sources/Pulse/SwiftUI/Pulse+SwiftUI.swift`, `Sources/Pulse/SwiftUI/Timeline+SwiftUI.swift` | 없음 |
| Compiler | 없음 | `Sources/PulseCore/Compiler/MotionPlan.swift` | 없음 |
| Evaluator | 없음 | `Sources/PulseCore/Evaluator/MotionPlan+Sample.swift` | 없음 |
| Description | 없음 | `Sources/PulseCore/Description/Timeline.swift`, `Sources/PulseCore/Description/Pulse.swift` | 없음 |
| 테스트 | `Tests/PulseCoreTests/TimelineBuilderControlFlowTests.swift`, `Tests/PulseCoreTests/MotionBuilderControlFlowTests.swift`, `Tests/PulseCoreTests/PlanPreparationTests.swift`, `Tests/PulseTests/BuilderControlFlowCompileTests.swift` | `Tests/PulseTests/PublicDSLCompileTests.swift` | 없음 |
| 문서 | `docs/04_release-0-4-0/` | `README.md`, `CHANGELOG.md`, `docs/timeline-initial-playback-troubleshooting.md`, `docs/03_performance-measurement/tech-spec.md`, `docs/03_performance-measurement/tech-spec.html` | 없음 |

계획 밖 변경: 없음.

- 바꾸지 않고 쓴 타입: `PulsePlayback`(`finishIfSettled` · `settledValues`), `PlaybackPlanCompiler`, `MotionTrack`, `PulseTransition`, `SpringCurve`, `PulsePlayback.onCompletion`.
- 연동한 것: 없음.
- 검증: 7단계 검증 명령 5개 종료 코드 0, 기기 자동 측정 30회(근거 2).
- 범위에서 뺀 것: 화면 갱신률, xctrace, `SpringCurve` 루프 닫힌 식(D-4).
- 안과 달라진 점: Spring Segment의 `settleLength` · `progress`는 저장한 곡선이 없을 때만 새로 만들어요(Segment init이 Spring이면 늘 만들어 두므로 쓰이지 않는 방어 코드예요). 데모 측정 화면은 클로저 안에서 `rowCount`를 읽지 않게 `count`로 복사해요. 둘 다 동작이 같아 결정 번호를 달지 않았어요.

### 버전 히스토리

| 날짜 | 내용 |
| --- | --- |
| 2026-12-06 | 처음 작성(조사 · 계획 · 검토 반영) |
| 2026-12-06 | 1단계(03 정리 · 아티팩트 · 커밋 · 푸시) |
| 2026-12-06 | 2~7단계 구현 기록, 근거 2에 고친 뒤 벤치 · 기기 수치 |
| 2026-12-06 | PR 전 검토 반영: 확인한 '확인 못 한 것' 5행 삭제, `[x]` 커밋 정정, 구현 기록 범위 |
| 2026-12-06 | 8단계 릴리스 기록(PR #44, `f82d337`, 태그 · GitHub 릴리스 0.4.0) |
