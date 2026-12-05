# Pulse 공개 문법 단순화 (0.3.0)

- 프로젝트: Pulse (Swift Package · iOS 17 · macOS 14 · Swift 6)
- 브랜치: `feat/0.3.0-api-simplification` (main `877621c`에서 땀)
- 상태: 구현 완료 (단계 8/8, `995ced2`, 2026-12-05)
- 작성일: 2026-12-05
- 출처: 사용자 요청(2026-12-05) "기능은유지하되 문법적으로 더 단순화 가능한지 파악해봐 복잡한 타깃이나 등등. 그리고 다른 라이브러리 레퍼런스참고해봐 swiftui스럽게 더 간결하게 바꿀수있는지나 등등"
- 같은 내용: `tech-spec.html` · https://claude.ai/artifact/UoSXBwyWHwQQaQt2cFrMGn

할 수 있는 동작은 하나도 빼지 않고 Pulse의 공개 문법을 줄여요. 자주 쓰는 호출(`Motion`, `TargetID`)은 짧게 쓰게 하고, 같은 일을 하는 정의(`PulseTarget` init, 완료 콜백)는 하나로 모으고, 0.2.0에서 예고한 0.1.0 deprecated 문법을 지워요. SwiftUI 관례와 이미 같은 문법(`.pulse(trigger:)`, `card.play(.bounce)`, `.transition(.pulse(.slide))`)은 그대로 둬요.

## 한눈에 보기: 고칠 문제 · 바뀌는 문법 · 구조 · 경계

main `877621c` 기준이에요.

### ① 고칠 문제: 같은 일을 하는 정의와 경로가 여럿이에요

![① 고칠 문제: 같은 일을 하는 정의와 경로가 여럿이에요](images/overview-1.svg)

```text
같은 일을 하는 정의와 경로 (main 877621c)
  5개  PulseTarget public init   선언 3가지 + values · id
  4개  Pulse init                TargetID · PulseTarget × [Motion] · Builder
  3개  완료 처리 경로             onCompletion · await completion · play(completion:)
  5개  0.1.0 deprecated          다음 마이너에서 지우기로 함
자주 쓰는데 장황한 호출
  Motion(properties: [ ])        README 16 · Demo 37 · Tests 102
  TargetID("…")                  Tests 114
```

- `PulseTarget`의 public init은 `PulseTarget.swift:56,74,81,94,109` 다섯 개예요. 그중 `:94`(`id: String`)는 0.2.0에서 deprecated예요.
- 완료 처리는 `PulsePlayback.onCompletion(_:)`(`PulsePlayback.swift:61`), `await completion`(`:74`), `Pulse` · `Timeline`에만 있는 `play(completion:)`(`Pulse+SwiftUI.swift:85`, `Timeline+SwiftUI.swift:26`) 세 경로예요.
- Property가 하나여도 `Motion(properties: [ ])`처럼 배열을 써요(`Motion.swift:31`). 출현 횟수는 `git grep -o` 기준이에요.

### ② 바뀌는 문법: 새 호출이 짧아지고, 지우는 것은 0.1.0 deprecated 5개뿐이에요

![② 바뀌는 문법: 새 호출이 짧아지고, 지우는 것은 0.1.0 deprecated 5개뿐이에요](images/overview-2.svg)

```text
지금 → 바꾼 뒤
  Motion(properties: [.scale(from: 1, to: 1.1)], …)
    → Motion(.scale(from: 1, to: 1.1), …)
  Pulse(target: TargetID("hero-card"))
    → Pulse(target: "hero-card")
  pulse.play(completion: { … })
    → pulse.play().onCompletion { … }      deprecated
  PulseTarget public init 5개
    → 3개 (호출 모양 그대로)
  AnimateEffect.bounce.play(on: card)
    → 삭제 · card.play(.bounce)            0.1.0
지우는 것은 0.1.0 deprecated 5개뿐이에요
```

- `Motion(properties:)`와 `TargetID("…")`는 지우지 않아요. 데이터에서 Motion을 만들 때는 배열 init을 계속 써요(R3, D-4).
- `PulseTarget` init을 합쳐도 `PulseTarget()`, `@PulseTarget(.hidden)`, `@PulseTarget("hero")`, `PulseTarget(id:)`가 그대로 컴파일돼요(근거 3 실험 2).
- `play(completion:)`은 경고만 내고 동작은 그대로예요. 0.4.0에서 지워요(D-13).

### ③ 구조: Description · Preset · SwiftUI Adapter만 바뀌어요

![③ 구조: Description · Preset · SwiftUI Adapter만 바뀌어요](images/overview-3.svg)

```text
레이어마다 바뀌는 타입
  SwiftUI Adapter  ~ PulseTarget  ~ View+Pulse
                   ~ Pulse+SwiftUI · Timeline+SwiftUI
                   - Preset+SwiftUI
  Preset           ~ AnimateEffect (- pulse)
  Description      ~ TargetID  ~ Motion
                   MotionProperty 그대로
  바뀌지 않음      Haptic / Spec
                   Compiler / Evaluator / Playback
+ 테스트 4개 · README · DocC · Demo · CHANGELOG
```

- PulseCore는 SwiftUI를 import하지 않아요. `TargetID` 리터럴과 `Motion` 가변 인자 init은 Foundation만 써요(`Scripts/check-core-imports.sh`).
- 재생 계산(`MotionPlan`, `PulsePlayback`)과 Pulse Spec JSON은 건드리지 않아요.

### ④ 경계: 이름 · 계층 · 타깃 · Spec · SwiftUI식 문법은 그대로예요

![④ 경계: 이름 · 계층 · 타깃 · Spec · SwiftUI식 문법은 그대로예요](images/overview-4.svg)

```text
그대로 두는 것
  이름 6개   AnimateTransition · AnimateEffect · Variable · Haptic · Playback · Timeline
  계층       Easing → Motion → Pulse → Timeline
  타깃       PulseCore · Pulse
  Spec       schemaVersion 1
  SwiftUI식  .pulse(trigger:) · .transition(.pulse(.slide)) · card.play(.bounce)
이번에 안 하는 것
  MotionValue 리터럴 · MotionProperty 오버로드 20개 정리
    .scale(from: 1, to: 2)가 ambiguous로 깨져요 (근거 3 실험)
  iOS 17 Transition 프로토콜 이전 (Q11)
  부모 전파 그룹 (Framer variants식)
```

- 이름과 계층은 철학 문서가 고정했어요(`docs/pulse-motion-system-core-philosophy.md:876`, `:853-871`). 두 타깃은 01 스펙 D-4예요.
- `MotionValue`에 정수 리터럴을 붙이면 정수만 쓴 호출이 `(Double, Double)`과 `(MotionValue, MotionValue)` 사이에서 모호해져요(근거 3 실험 1).

## 요약

Pulse 0.3.0의 공개 문법 정리예요. 기능은 그대로 두고, 자주 쓰는 호출을 줄이고, 같은 일을 하는 정의를 모으고, 0.1.0 deprecated 문법을 지워요. 2026-12-05에 승인받아 `feat/0.3.0-api-simplification`에서 구현해요.

### 범위

| 구분 | 내용 |
| --- | --- |
| 한다 | 0.1.0 deprecated 5개 삭제(R1) |
| 한다 | `TargetID`를 문자열 리터럴로 쓰게 함(R2) |
| 한다 | `Motion(_ properties: MotionProperty..., …)` 가변 인자 init 추가(R3) |
| 한다 | `PulseTarget` public init 5개를 3개로(R5) |
| 한다 | `Pulse` · `Timeline`의 `play(completion:)` deprecated(R6) |
| 한다 | README · DocC · 소스 문서 주석 · Demo · CHANGELOG를 새 문법으로(R8, R9) |
| 안 한다 | 이름 6개, 계층 `Easing → Motion → Pulse → Timeline`, 두 SwiftPM 타깃, Pulse Spec 스키마 바꾸기 |
| 안 한다 | `MotionValue` 리터럴과 `MotionProperty` 오버로드 20개 정리(D-5) |
| 안 한다 | 새 공개 개념(부모 전파 그룹), `.pulse(trigger:)` 인자 바꾸기, `Easing`을 평평하게 하기 |
| 한다 | 한 브랜치에서 0.3.0을 준비해 머지하고 태그 · 릴리스로 배포해요(D-14) |
| 정하지 않은 것 | 없음. Q1~Q11은 승인 때 추천대로 정했어요(2026-12-05) |

### 남은 결정

| 번호 | 질문 | 추천 |
| --- | --- | --- |
| Q1 | "복잡한 타깃"을 SwiftUI의 `PulseTarget`으로 보고, SwiftPM 타깃 두 개는 그대로 둘까요? | 네 |
| Q2 | Target은 T-A(선언 · 연결 · 재생 3단계 유지, init 정리, `TargetID` 리터럴)로 갈까요? | 네 |
| Q3 | deprecated 정책은 P-A(0.1.0 deprecated는 0.3.0에서 지우고, 이번에 바꾼 것은 0.3.0에서 deprecated, 0.4.0에서 삭제)로 할까요? | 네 |
| Q4 | `PulseTarget(id: "hero-card")`가 리터럴로 경고 없이 컴파일되는 것을 받아들이고, 문서는 `@PulseTarget("hero-card")`만 보여 줄까요? | 네 |
| Q5 | `Motion` 가변 인자 init을 더하고 `properties:` 배열 init은 deprecated 없이 둘까요? | 네 |
| Q6 | `play(completion:)`을 deprecated로 하고 `play().onCompletion { }`으로 안내할까요? | 네 |
| Q7 | `.pulse(trigger:)`의 인자 4개와 `.pulseOnAppear`는 그대로 둘까요? | 네 |
| Q8 | `MotionValue` 리터럴과 오버로드 20개 정리는 이번에 하지 않을까요? | 네(안 함) |
| Q9 | `easing: .spring(.basic)`을 `easing: .basic`처럼 평평하게 만드는 일은 하지 않을까요? | 네(안 함) |
| Q10 | 철학 문서 예시(`:344-346`)를 `@PulseTarget("hero-card")`로 고칠까요? | 네 |
| Q11 | `AnyTransition` 확장을 iOS 17 `Transition` 프로토콜로 옮기는 일은 별도 기획으로 뺄까요? | 네 |

### 확인 못 한 것

| 무엇 | 왜 못 했나 | 영향 받는 곳 | 확인할 방법 |
| --- | --- | --- | --- |
| `AnyTransition.pulse`를 `Transition` 프로토콜로 옮겨도 `.transition(.pulse(.slide))` 호출 모양이 같은지 | 이번 범위 밖이라 실험하지 않았어요 | Q11 | 별도 기획에서 실험 |
| View identity가 깨지는 구체적인 경우 | 코드 조사가 테스트 · 문서에서 근거를 못 찾았어요 | D-2(T-A는 `@State` store를 그대로 씀) | 별도 조사 |
| "복잡한 타깃"이 SwiftPM 타깃을 뜻하는지 | 요청 원문이 두 해석 모두 돼요 | Q1 | 사용자 답 |
| 웹: `.animation(_:value:)`, `Animation.spring(duration:bounce:)`, `accessibilityReduceMotion`, `.transition(.blurReplace)` 예, Compose `updateTransition`, parameter packs, `@Observable`, `@Entry` 백포트 | Apple 문서 JSON이 404거나 못 읽었어요 | 이 스펙에서 쓰지 않음 | 필요해지면 다시 조사 |
| 웹: keyframeAnimator 예제, symbolEffect `options: .repeat(1)` 예제 | 조사 도구가 기억으로 쓴 예제예요. 시그니처만 공식 JSON으로 확인했어요 | 근거 2 | Apple 문서 본문 |
| 웹: Lottie · Shimmer 최소 버전, Rive 입력 방식, 시퀀싱 라이브러리(AnimationKit 등) 문법 | 검색 요약으로만 봤어요 | 근거 2 대조표 | 저장소 README 직접 확인 |
| 웹 출처끼리 다른 곳: Framer `staggerChildren`과 `delayChildren: stagger()`, Pow 최소 버전과 `conditionalEffect` 위치 | 출처가 서로 달라요 | 부모 전파 그룹(안 함), D-9 근거 | 채택하면 다시 확인 |
| `.claude/skills/motion-graph-gif/SKILL.md` | 코드 조사가 열지 않았어요 | 없음(공개 API 아님) | 6단계에서 README GIF 렌더러 코드가 새 문법으로 컴파일되는지 `swift build --build-tests`로 확인 |

## 개념 정리

| 개념 | 한 줄 뜻 | 이 기능에서 왜 필요한가 | 자세한 곳 |
| --- | --- | --- | --- |
| Target(`PulseTarget`) | View를 보관하지 않는 상태 핸들이에요. `@State` store에 `TargetID`와 `MotionValues`를 둬요(`PulseTarget.swift:4-8,47`) | init 정리(R5)와 Target 대안 비교(D-2)의 대상이에요 | 근거 1 |
| TargetID | 문자열을 감싼 값이에요. Pulse Spec JSON의 `"target"`이고 Registry가 마운트된 View를 찾는 키예요(`Pulse.swift:7`, `SwiftUITargetRegistry.swift:104`) | 리터럴로 써도 Spec과 Registry는 그대로여야 해요(R2) | 근거 1 |
| 리터럴 표현(`ExpressibleBy…Literal`) | 리터럴을 그 타입 자리에 바로 쓰게 하는 프로토콜이에요. `PlayCount`가 이미 정수 리터럴을 받아요(`Pulse.swift:97`) | R2가 같은 관례를 따라요. `TargetID("x")`도 리터럴 강제 변환(SE-0213)으로 해석되지만 `init(stringLiteral:)`가 같은 `rawValue`를 넣어 뜻이 같아요 | 근거 3 |
| 오버로드 해석 | 리터럴은 기본 타입(정수는 `Int`, 실수는 `Double`)과 맞는 쪽을 먼저 골라요. 둘 다 기본 타입이 아니면 모호해요 | `MotionValue` 리터럴을 안 하는 이유예요(D-5) | 근거 3 실험 1 |
| 완료 경로 | `onCompletion`(다음 런루프에 한 번), `await completion`, `play(completion:)` | R6에서 두 경로만 남겨요 | `PulsePlayback.swift:45-82` |
| deprecated 단계 | 한 마이너 동안 경고를 내고 다음 마이너에서 지워요(`CHANGELOG.md:7`) | R1 · R6 · D-13 | 근거 1 |

## 요구사항과 동작

| 번호 | 조건 | 결과 | 예외 · 비고 | 결정 |
| --- | --- | --- | --- | --- |
| R1 | 0.3.0 빌드 | `AnimateEffect.play(on:)`, `AnimateTransition.play(on:)`, `AnimateEffect.pulse`, `PulseTarget.init(id: String)`, `pulseOnAppear(_:motions:)`가 없어요 | R2 뒤에는 `PulseTarget(id: "x")`가 `init(id: TargetID?, values:)`로 다시 컴파일되고 뜻도 같아요(Q4) | D-1 |
| R2 | `TargetID` 자리에 문자열 리터럴 | `Pulse(target: "hero-card")`가 `Pulse(target: TargetID("hero-card"))`와 같아요 | Spec JSON의 `"target"`과 `TargetID("…")` init은 그대로예요 | D-3 |
| R3 | `Motion(_ properties: MotionProperty..., easing:, duration:, delay:)` 호출 | `Motion(properties: [...])`와 `==`예요 | 인자가 0개여도 컴파일돼요. 지금 `properties: []`처럼 검사기가 개발 오류로 알려요 | D-4 |
| R4 | `MotionProperty` 호출 | `.scale(from: 1, to: 2)`, `.scale(from: 1, to: .variable("x"))`, `Double` 변수와 Variable을 섞은 호출이 지금처럼 컴파일돼요 | 오버로드 20개를 그대로 둬요 | D-5 |
| R5 | `PulseTarget` 생성 | public init이 3개예요: `(_ initialVisibility:)`, `(_ name:, _ initialVisibility: = .visible)`, `(id: TargetID? = nil, values: = MotionValues())` | `PulseTarget()`, `PulseTarget(values:)`, `PulseTarget(id:)`, `@PulseTarget`은 그대로 컴파일돼요. `id`가 `nil`이면 UUID를 써요 | D-6 |
| R6 | `Pulse.play(completion:)` · `Timeline.play(completion:)` 호출 | deprecated 경고가 나고 동작은 그대로예요 | 대체: `play().onCompletion { }`, `await play().completion` | D-7 |
| R7 | 기능 유지 | Target 재생, serial · parallel · stagger, Transition, Effect, Haptic, Variable, playCount · direction · interruption, 완료 콜백, ReduceMotion, Spec JSON 테스트가 모두 통과해요 | 기존 테스트는 고치지 않고 새 테스트 4개만 더해요(Tests에 0.1.0 호출 0건) | D-1 |
| R8 | 0.3.0 CHANGELOG | `추가` · `변경` · `삭제` · `Deprecated` 절과 0.2.0 → 0.3.0 대응표가 있어요 | 형식은 0.2.0 절(`CHANGELOG.md:5-33`)과 같아요. 0.2.0에서 deprecated였던 `PulseTarget(id: String)`이 리터럴로 다시 컴파일되는 점을 적어요(Q4) | D-13 |
| D-15 | `TargetID.init`을 함수 참조로 쓰는 코드가 리터럴 init과 겹쳐 모호해지는 것을 받아들이고 CHANGELOG에 옮기는 법을 적어요. GIF 렌더러(`ReadmeGIFRenderer.swift`)는 `[TargetID]` 리터럴 배열로 고쳐요 | 3단계 빌드에서 `ambiguous use of 'init'`이 났어요. 리터럴을 빼면 R2가 사라지고, 클로저 `{ TargetID($0) }`와 리터럴 배열은 그대로 컴파일돼요(근거 3 실험 3) | 구현 · 2026-12-05 | R2, 3 · 8단계 |
| D-16 | Demo는 계획한 18줄 밖의 여러 줄 `properties: [` 배열 15곳과 `[property]` 2곳도 가변 인자로 바꿔요 | 사용자가 "데모코드도 레거시코드는 변경해"를 요청했어요. 7단계 `git grep` 패턴(`properties: \[\.`)은 줄 끝 `[`를 잡지 않아요 | 사용자 요청 · 2026-12-05 | R9, 7단계 |
| D-17 | README 설치 안내의 버전을 `0.3.0`으로 올려요 | D-14로 0.3.0을 배포해요 | 사용자 요청(D-14) · 2026-12-05 | 6단계 |
| R9 | README · DocC · 소스 문서 주석 · Demo | 리터럴 Property 목록은 가변 인자 `Motion(...)`으로, `TargetID("…")`는 리터럴로 써요. 지운 문법과 deprecated 문법이 0회예요 | `properties:` 배열 init은 데이터에서 만드는 예에만 남겨요 | D-4, D-3 |
| R10 | SwiftUI 관례와 이미 같은 API | `.pulse(trigger:)`, `.pulseOnAppear`, `.transition(.pulse(_:))`, `card.play(.bounce)`, `Haptic`, `.pulseReduceMotion`의 시그니처가 그대로예요 | 새 `SwiftUIConventionTests`가 공개 import로 컴파일해 확인해요. 지금 `PublicDSLCompileTests`는 이 시그니처를 다루지 않아요 | D-8 |

## 구현 설계

![API 단순화 아키텍처 변경(안)](images/api-simplification-arch-plan.svg)

```text
범례 (안): + 추가   ~ 변경   - 삭제   (그대로) 바꾸지 않고 씀   지운 멤버는 [-…-]

테스트 · 문서 · 데모                       + 새 테스트 4개  MotionSyntax · TargetIDLiteral · PulseTargetInit · SwiftUIConvention
                                           ~ README · DocC · CHANGELOG  새 문법으로 갱신 · 0.3.0 대응표
                                           ~ PulseDemo  properties: [ ] · TargetID("…") 18줄
SwiftUI Adapter Pulse                      ~ PulseTarget  public init 5개 → 3개 · [-init(id: String)-]
                                           ~ Pulse+SwiftUI · Timeline+SwiftUI  play(completion:) deprecated
                                           ~ View+Pulse  [-pulseOnAppear(_ initialVisibility:)-]
                                           - Preset+SwiftUI  [-AnimateEffect.play(on:)-] · [-AnimateTransition.play(on:)-]
                                           (그대로) PulseTarget+Play  card.play(.bounce) 그대로
Compiler / Evaluator / Playback PulseCore  (그대로) PulsePlayback  onCompletion · await completion 그대로
Haptic / Spec PulseCore                    (그대로) PulseSpec  schemaVersion 1 · target 문자열 그대로
Preset PulseCore                           ~ AnimateEffect  [-pulse (0.1.0 deprecated)-]
Description PulseCore                      ~ TargetID  + ExpressibleByStringLiteral
                                           ~ Motion  + init(_ properties: MotionProperty..., …)
                                           (그대로) MotionProperty  정적 생성 20개 그대로

흐름: 새 테스트 4개 → Motion(공개 import로 검사), PulseTarget → TargetID(id), PulseTarget+Play → Pulse+SwiftUI · Timeline+SwiftUI(Pulse(target:).play()), Pulse+SwiftUI · Timeline+SwiftUI → PulsePlayback(play() · onCompletion), PulseSpec → TargetID(target 문자열), Motion → MotionProperty(properties)
```

### 레이어별로 둘 것

main `877621c` 기준이에요.

| 레이어 | 추가 | 변경 | 그대로 씀 |
| --- | --- | --- | --- |
| Description (PulseCore) | `extension TargetID: ExpressibleByStringLiteral`(`Pulse.swift:7-17` 옆), `Motion.init(_:easing:duration:delay:)`(`Motion.swift:31` 옆) | 문서 주석 예제 `Motion.swift:82`, `Pulse.swift:137,220-221` | `MotionProperty` 정적 생성 20개(`Motion.swift:181-280`), `MotionValue`, `Pulse`, `Timeline`, `TimelineNode`, `MotionBuilder`, `Easing`, `PlayCount` |
| Preset (PulseCore) | 없음 | `AnimateEffect.pulse` 삭제(`AnimateEffect.swift:66-68`) | `AnimateTransition`, 나머지 Effect |
| Haptic / Spec (PulseCore) | 없음 | 없음 | `Haptic`, `PulseHaptic`, `PulseSpec` |
| Compiler / Evaluator / Playback (PulseCore) | 없음 | 없음 | `PulsePlayback`, `PulseSchedule`, `TimelineSchedule` |
| SwiftUI Adapter (Pulse) | 없음 | `PulseTarget` init 합치기와 `init(id: String)` 삭제(`PulseTarget.swift:78-114`), `play(completion:)` deprecated(`Pulse+SwiftUI.swift:85`, `Timeline+SwiftUI.swift:26`), `pulseOnAppear(_:motions:)` 삭제(`View+Pulse.swift:79-87`), `Preset+SwiftUI.swift` 파일 삭제, 문서 주석 예제 `View+Pulse.swift:12`, `Pulse+SwiftUI.swift:93`, `PulseTarget+Play.swift:16`, `Transition+Pulse.swift:37` | `.pulse(trigger:)`, `.pulseOnAppear(target:)`, `.pulseTarget`, `PulseTarget+Play`의 `play` 3개, `AnyTransition.pulse`, `PulseReduceMotion` |
| 테스트 · 문서 · 데모 | `MotionSyntaxTests`, `TargetIDLiteralTests`, `PulseTargetInitTests`, `SwiftUIConventionTests` | README, DocC 3파일(`Pulse.md`, `GettingStarted.md`, `PulseCore.md`), Demo 18줄, CHANGELOG, 철학 문서 `:344-346`(Q10) | 기존 테스트 전부 |

### 바뀌는 호출

| 후보 | 지금 문법 | 새 문법 | 기능 손실 | 코드 근거 |
| --- | --- | --- | --- | --- |
| Motion | `Motion(properties: [.scale(from: 1, to: 1.1)], easing: .spring(.basic))` | `Motion(.scale(from: 1, to: 1.1), easing: .spring(.basic))` | 없음(`properties:` 유지) | `Motion.swift:31` |
| TargetID | `Pulse(target: TargetID("hero-card")) { … }` | `Pulse(target: "hero-card") { … }` | 없음 | `Pulse.swift:7-17` |
| PulseTarget 생성 | init 5개 | init 3개. 호출 모양은 그대로 | 없음 | `PulseTarget.swift:56-114` |
| 완료 | `pulse.play(completion: { state in … })` | `pulse.play().onCompletion { state in … }` | 없음 | `Pulse+SwiftUI.swift:85`, README:646 1회 |
| Preset 재생(0.1.0) | `AnimateEffect.bounce.play(on: card)` | `card.play(.bounce)` | 없음 | `Preset+SwiftUI.swift:5` |
| 나타날 때(0.1.0) | `.pulseOnAppear(.hidden) { … }` | `.pulseOnAppear { … }` 또는 `@PulseTarget(.hidden)` + `target:` | 없음 | `View+Pulse.swift:80` |
| Effect 이름(0.1.0) | `AnimateEffect.pulse` | `AnimateEffect.pop` | 없음 | `AnimateEffect.swift:67` |

### SwiftUI · 다른 라이브러리와 대조

요청한 "다른 라이브러리 레퍼런스"와 "SwiftUI스럽게"를 관례마다 대조했어요. 근거는 근거 2예요.

| 관례 | 레퍼런스 | Pulse 지금 | 판단 |
| --- | --- | --- | --- |
| 값이 바뀌면 재생 | `keyframeAnimator(…trigger:)`, `phaseAnimator(_:trigger:)`, `sensoryFeedback(_:trigger:)`, `symbolEffect(_:value:)`, Pow `.changeEffect(_:value:)` | `.pulse(trigger:) { … }` | 이미 같아요. 그대로 둬요(D-8) |
| 프리셋은 leading-dot static 멤버 | `symbolEffect(.bounce)`, `Animation.snappy`, `Transition.slide`, Pow `.jump(height:)` | `card.play(.bounce)`, `.transition(.pulse(.slide))` | 이미 같아요. 이름 `AnimateEffect` · `AnimateTransition`은 철학 문서가 고정했어요 |
| 선언 → 연결 → 조작 | `@FocusState` + `.focused($f, equals:)` + 대입(3단계), `@Namespace` + `matchedGeometryEffect(id:in:)`(2단계) | `@PulseTarget var card` + `.pulseTarget(card)` + `card.play(…)`(3단계) | FocusState와 같은 단계 수예요. 정리만 해요(D-2) |
| id를 문자열로 바로 넘김 | `matchedGeometryEffect(id: "box", in:)`, `.id(_:)`, `scrollTo(id)`(제네릭 `Hashable`) | `TargetID("hero-card")` | 호출 모양을 맞춰 리터럴로 써요(D-3). 기제는 `Hashable` 제네릭이 아니라 리터럴 프로토콜이에요 |
| 완료 콜백 | `withAnimation(_:completionCriteria:_:completion:)`, Lottie `.animationDidFinish { }` | `onCompletion` · `await completion` · `play(completion:)` | 두 경로만 남겨요(D-7) |
| 여러 요소의 순서 · 동시 · 간격 | GSAP `timeline().to()` 위치 파라미터, Motion `animate([...])` 배열과 `stagger()`, VDAnimation `Sequential { }` · `Parallel { }` | `Timeline { serial { } parallel { } stagger(interval:) { } }` | 이미 같은 모양이에요. 그대로 둬요 |
| 부모가 자식에게 순서 전파 | Framer variants `delayChildren: stagger()`, Compose `animateEnterExit` | 없음. 자식마다 `Pulse(target:)` | 새 공개 개념이라 안 해요. 철학 문서가 공개 계층 추가를 막아요(`:865-874`) |
| 선언형 재생 상태 | Lottie `.playing()`(옛 `play()`는 deprecated), Rive Data Binding | 명령형 `card.play(…)`, 값 기반은 `.pulse(trigger:)` | 값 기반 경로가 이미 있어요(T-C). 그대로 둬요 |
| 커스텀 전환 | iOS 17 `protocol Transition`(`body(content:phase:)`) | `AnyTransition.pulse(_:)` 확장 | 호출 모양이 같아도 되는지 확인 못 했어요. 별도 기획(Q11) |

### Target 대안 비교

| 안 | 문법 예 | 잃는 것 | 근거 |
| --- | --- | --- | --- |
| T-A 3단계 유지 + 정리(추천) | `@PulseTarget var card` / `.pulseTarget(card)` / `card.play(.bounce)` | 없음 | 웹 FocusState 3단계, `PulseTarget.swift:11` |
| T-B id만(matchedGeometryEffect식) | `.pulseTarget("card")` / `Pulse(target: "card") { }.play()` | 선언마다 정하는 `.hidden` 시작 표시, body에서 `isPlaying` 관찰 | `PulseTarget.swift:142-146` |
| T-C 값 바인딩(FocusState · scrollPosition식) | `@State var bump = 0` / `.pulse(trigger: bump) { AnimateEffect.bounce }` / `bump += 1` | View 하나는 이미 돼요. 여러 View Timeline과 pause · seek 핸들은 안 돼요 | `View+Pulse.swift:133-135`, `Timeline+SwiftUI.swift:13` |
| T-D 부모 전파(Framer variants식) | 예시 문법만 있어요 `VStack { }.pulseGroup(stagger: 0.05)` | 공개 계층에 새 개념이 생겨요 | `philosophy.md:865-874` |

### 갱신 규모

`git grep` 기준이에요(main `877621c`).

| 대상 | 줄 수 | 처리 단계 |
| --- | --- | --- |
| README · DocC 3파일의 `properties: [.`, `TargetID("`, `play(completion:` | 20줄 | 6단계 |
| Demo의 `properties: [.`, `TargetID("` | 18줄 | 7단계 |
| Sources 문서 주석(`///`)의 같은 패턴 | 8줄(6파일). Preset 정의 코드(`AnimateEffect.swift:24-62`, `AnimateTransition.swift:33`)와 `MotionTrack.swift:9`는 문서가 아니라 그대로 둬요 | 각 파일을 고치는 단계(1 · 2 · 3 · 5 · 6단계) |
| Tests | 고치지 않음. 새 테스트 4개 | 1 · 3 · 4 · 8단계 |

## 결정과 질문

### 결정

| 번호 | 결정 | 이유 | 정한 사람 · 날짜 | 반영한 곳 |
| --- | --- | --- | --- | --- |
| D-1 | 0.1.0 deprecated 5개를 0.3.0에서 지우고, 이름 6개 · 계층 · 두 타깃 · Spec 스키마는 그대로 둬요. 기능은 하나도 빼지 않아요 | 이미 정한 정책과 제약이에요(`CHANGELOG.md:7`, `philosophy.md:876`, 01 스펙 D-4). "기능은 유지"는 요청이에요 | 프로젝트 문서 · 사용자 요청 2026-12-05 | R1, R7, 2단계 |
| D-2 | Target 모델은 T-A(3단계 유지 + init 정리 + `TargetID` 리터럴)예요 | (추천) T-A는 잃는 기능이 없고 FocusState와 단계 수가 같아요. / T-B는 `.hidden` 시작 표시와 `isPlaying` 관찰을 잃어요. / T-C는 여러 View Timeline과 `PulsePlayback` 핸들이 안 돼요. / T-D는 새 공개 개념이라 철학 문서와 부딪혀요 | 사용자 · 2026-12-05(Q2 승인 때 추천 채택) | R2, R5 |
| D-3 | `extension TargetID: ExpressibleByStringLiteral`을 더해요 | (추천) 리터럴: init 수가 그대로이고 `PlayCount`의 정수 리터럴 관례와 같아요. / `Pulse(target: String)` 오버로드: `Pulse` init이 4개에서 6개로 늘어요. / 그대로: `TargetID(` 호출이 Tests 114 · README 3 · Demo 1 · DocC 1회로 남아요 | 사용자 · 2026-12-05(Q2 승인 때 추천 채택) | R2, 3단계 |
| D-4 | `Motion` 가변 인자 init을 더하고 `properties:` 배열 init은 deprecated 없이 둬요 | (추천) 가변 인자: 한 줄 호출이 짧아지고 배열 init은 Spec · 데이터에서 계속 써요. / Builder `Motion(easing:) { .scale(...) }`: 철학 문서 의사 코드(`:789, 819-820`)와 비슷하지만 `MotionBuilder` 클로저와 헷갈려요. / 그대로: 가장 많이 쓰는 호출이 계속 장황해요 | 사용자 · 2026-12-05(Q5 승인 때 추천 채택) | R3, R9, 1단계 |
| D-5 | `MotionValue` 리터럴과 `MotionProperty` 오버로드 20개 정리는 하지 않아요 | (추천) 그대로: 호출 모양이 같아서 줄어드는 것은 정의 수뿐이에요. / 리터럴 + 섞인 오버로드 10개 삭제: `.scale(from: 1, to: 2)`처럼 정수만 쓴 호출이 ambiguous로 깨져요(근거 3 실험 1). / 리터럴 + `@_disfavoredOverload`: 컴파일은 되지만 밑줄로 시작하는 비공식 속성에 기대고, `Double` 변수와 Variable을 섞은 호출이 `.constant(d)` 없이는 깨져요 | 사용자 · 2026-12-05(Q8 승인 때 추천 채택) | R4 |
| D-6 | `PulseTarget.init(values:)`(`:81`)와 `init(id: TargetID, values:)`(`:109`)를 `init(id: TargetID? = nil, values: = MotionValues())` 하나로 합치고 `init(id: String)`(`:94`)을 지워요. `init(_ initialVisibility:)`에는 기본값을 주지 않아요 | (추천) 합치기: 기존 호출이 모두 그대로 컴파일돼요(근거 3 실험 2). / `init(values:)`를 internal로: 사용자의 `PulseTarget(values:)`가 깨져요. / 그대로: R1 삭제분만 빠져 4개예요 | 사용자 · 2026-12-05(Q2 승인 때 추천 채택) | R5, 4단계 |
| D-7 | 완료 처리는 `onCompletion`과 `await completion` 두 경로만 남기고 `play(completion:)`은 deprecated로 해요 | (추천) deprecated: Target · Pulse · Timeline이 같은 문법을 써요. / `PulseTarget.play`에도 `completion:` 추가: `withAnimation(completion:)`과 맞지만 같은 일을 하는 길이 늘어요. / 그대로: 경로 3개가 남아요 | 사용자 · 2026-12-05(Q6 승인 때 추천 채택) | R6, 5단계 |
| D-8 | `.pulse(trigger:)`의 인자 4개와 `.pulseOnAppear`, `playCount` · `direction` · `interruption` 기본값 인자, `Pulse` init 4개, `MotionBuilder` 결과 두 종류, `TimelineNode` 공개 case는 그대로 둬요 | `trigger:`는 keyframeAnimator · sensoryFeedback과 같은 라벨이에요. `playsOnAppear:`와 `_ initialVisibility`는 각각 유일한 경로예요(`View+Pulse.swift:37-77`). 옵션 인자는 호출에서 필요할 때만 보여요. `Pulse` init은 Core가 SwiftUI를 import하지 않으려고 `TargetID` · `PulseTarget` 판으로 나뉘어요. `[Motion]` 결과는 `AnyTransition.pulse(motions:)`가 "Haptic 없음"을 타입으로 알려요(`Transition+Pulse.swift:41`). `TimelineNode` case는 Spec Codable이 써요(`PulseSpec.swift:428-470`) | 사용자 · 2026-12-05(Q7 승인 때 추천 채택) | R10, 8단계 |
| D-9 | `easing: .spring(.basic)`은 그대로 둬요 | Bezier는 duration이 꼭 필요하고 Spring은 아니어서(`Motion.swift:16-18`) 종류가 호출에서 보여야 해요 | 사용자 · 2026-12-05(Q9 승인 때 추천 채택) | 범위 |
| D-10 | `PulseTarget(id: "hero-card")`가 리터럴로 경고 없이 컴파일되는 것을 받아들이고, 문서는 `@PulseTarget("hero-card")`만 보여 줘요 | (추천) 받아들이기: 뜻이 같고 `id:` 라벨 init은 `values:`와 함께 쓸 때 필요해요. / `init(id: String)`을 deprecated로 남기기: 리터럴이 `String` 쪽을 골라 경고가 나지만 D-1의 삭제와 어긋나요 | 사용자 · 2026-12-05(Q4 승인 때 추천 채택) | R1, R8 |
| D-11 | `AnyTransition` 확장을 iOS 17 `Transition` 프로토콜로 옮기는 일은 이번에 하지 않아요 | 호출 모양이 같은지 확인하지 못했고 공개 문법을 줄이는 일과 목적이 달라요 | 사용자 · 2026-12-05(Q11 승인 때 추천 채택) | 범위 |
| D-12 | 철학 문서 예시(`:344-346`)를 `@PulseTarget("hero-card")`로 고치고 결정 문장(`:841-876`)은 그대로 둬요 | 예시가 0.2.0에서 deprecated였던 모양이라 권장 문법과 달라요 | 사용자 · 2026-12-05(Q10 승인 때 추천 채택) | 6단계 |
| D-14 | 한 브랜치(`feat/0.3.0-api-simplification`)에서 1~8단계를 모두 끝낸 뒤 PR 하나로 머지하고 0.3.0 태그와 GitHub 릴리스를 만들어요. README GIF와 데모의 레거시 문법도 함께 고쳐요 | 사용자가 "한브랜치로 0.3.0준비를 모두 진행후 머지후 배포"를 요청했어요 | 사용자 · 2026-12-05 | 범위, 8단계 |
| D-13 | deprecated 정책은 P-A예요: 0.1.0 deprecated는 0.3.0에서 지우고, 이번에 바꾼 것(`play(completion:)`)은 0.3.0에서 deprecated, 0.4.0에서 지워요 | (추천) P-A: 0.2.0과 같은 방식이라 사용자가 경고를 한 번은 봐요. / P-B 바로 지우기: 0.x라 허용되지만 경고 없이 깨져요. / P-C 1.0까지 남기기: 정의가 쌓여 이번 목표와 어긋나요 | 사용자 · 2026-12-05(Q3 승인 때 추천 채택) | R6, R8 |

### 질문

| 번호 | 질문 | 추천 | 이유 | 답 |
| --- | --- | --- | --- | --- |
| Q1 | "복잡한 타깃"을 SwiftUI의 `PulseTarget`으로 보고, SwiftPM 타깃 두 개(PulseCore, Pulse)는 그대로 둘까요? | 네 | 두 타깃은 01 스펙 D-4와 `check-core-imports.sh`로 정해져 있어요 | 네 · 승인 때 추천 채택 (2026-12-05) |
| Q2 | Target은 T-A(3단계 유지, init 5개를 3개로, `TargetID` 문자열 리터럴)로 갈까요? | 네 | 다른 안은 기능을 잃거나 철학 문서와 부딪혀요(Target 대안 비교) | 네 · 승인 때 추천 채택 (2026-12-05) |
| Q3 | deprecated 정책은 P-A로 할까요? | 네 | 0.2.0과 같은 방식이에요(D-13) | 네 · 승인 때 추천 채택 (2026-12-05) |
| Q4 | `PulseTarget(id: "hero-card")`가 리터럴로 경고 없이 컴파일되는 것을 받아들이고, 문서는 `@PulseTarget("hero-card")`만 보여 줄까요? | 네 | 뜻이 같고 `id:` init은 `values:`와 함께 필요해요(D-10) | 네 · 승인 때 추천 채택 (2026-12-05) |
| Q5 | `Motion` 가변 인자 init을 더하고 `properties:` 배열 init은 deprecated 없이 둘까요? | 네 | 배열 init은 Spec · 데이터에서 만들 때 필요해요 | 네 · 승인 때 추천 채택 (2026-12-05) |
| Q6 | `Pulse` · `Timeline`의 `play(completion:)`을 deprecated로 하고 `play().onCompletion { }`으로 안내할까요? | 네 | 같은 문법이 Target에도 통해요. README에서 1회만 써요 | 네 · 승인 때 추천 채택 (2026-12-05) |
| Q7 | `.pulse(trigger:)`의 인자 4개와 `.pulseOnAppear`, 옵션 인자, `Pulse` init 4개는 그대로 둘까요? | 네 | SwiftUI `trigger:` 관례와 같고, 지우면 경로가 사라져요(D-8) | 네 · 승인 때 추천 채택 (2026-12-05) |
| Q8 | `MotionValue` 리터럴과 `MotionProperty` 오버로드 20개 정리는 이번에 하지 않을까요? | 네(안 함) | 정수만 쓴 흔한 호출이 깨지거나 비공식 속성에 기대야 해요(근거 3 실험 1) | 네 · 승인 때 추천 채택 (2026-12-05) |
| Q9 | `easing: .spring(.basic)`을 `easing: .basic`처럼 평평하게 만드는 일은 하지 않을까요? | 네(안 함) | 종류가 호출에서 보여야 duration 규칙이 읽혀요(D-9) | 네 · 승인 때 추천 채택 (2026-12-05) |
| Q10 | 철학 문서 예시(`:344-346`)를 `@PulseTarget("hero-card")`로 고칠까요? | 네 | 예시가 권장 문법과 달라요(D-12) | 네 · 승인 때 추천 채택 (2026-12-05) |
| Q11 | `AnyTransition` 확장을 iOS 17 `Transition` 프로토콜로 옮기는 일은 별도 기획으로 뺄까요? | 네 | 호출 모양이 같은지 확인하지 못했어요(D-11) | 네 · 승인 때 추천 채택 (2026-12-05) |

## 개발 체크리스트

검증 명령: `swift build` (`.github/workflows/ci.yml:24`), `swift test` (`ci.yml:26`), `sh Scripts/check-core-imports.sh` (`ci.yml:28`), `xcodebuild -project Demo/PulseDemo/PulseDemo.xcodeproj -scheme PulseDemo -configuration Release -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build -quiet` (`ci.yml:39-46`), `sh Scripts/build-docs.sh .build/docs-site Pulse` (`.github/workflows/docs.yml:26`)

### 1. Motion 가변 인자 init (R3, R4)

대상: Description `Sources/PulseCore/Description/Motion.swift`(init 추가, 문서 주석 `:82`), 새 `Tests/PulseCoreTests/MotionSyntaxTests.swift`(`import PulseCore`, `@testable` 아님)

건드리지 않을 것: `MotionProperty` 정적 생성 20개, `PulseSpec.swift`의 Motion Codable, `MotionTrack`

완료 조건: `swift test --filter "MotionSyntaxTests|MotionTests|VariableTests"` 종료 코드 0, `git grep -n -E '///.*properties: \[\.' -- Sources/PulseCore/Description/Motion.swift` 종료 코드 1

- [x] 검사 먼저: `MotionSyntaxTests` 추가. 지금은 컴파일 실패로 종료 코드 1 — 확인: 실패 `swift test --filter MotionSyntaxTests` 종료 코드 1(`877621c`에 테스트만 넣어 돌림, `missing argument label 'properties:' in call`) → 통과 `swift test --filter "MotionSyntaxTests|MotionTests|VariableTests|TargetIDLiteralTests|PulseSpecTests|PulseTargetInitTests|PulseTargetTests|PulseTargetAdapterTests|TargetAPITests"` 종료 코드 0 (`1d9e2f3`)
  - `Motion(.scale(from: 1, to: 1.1), easing: .spring(.basic)) == Motion(properties: [.scale(from: 1, to: 1.1)], easing: .spring(.basic))`
  - `.scale(from: 1, to: 2)`, `.scale(from: 1, to: .variable("x"))`, `let d = 2.0; .scale(from: d, to: .variable("x"))`가 컴파일됨(R4)
- [x] `public init(_ properties: MotionProperty..., easing: Easing, duration: TimeInterval? = nil, delay: TimeInterval = 0)` 추가 — 확인: `MotionSyntaxTests` 종료 코드 0(위 필터, 31개 + 25개) (`1d9e2f3`)
- [x] 문서 주석 `Motion.swift:82`를 가변 인자로 — 확인: `git grep -n -E '///.*properties: \[\.' -- Sources/PulseCore/Description/Motion.swift` 종료 코드 1 (`1d9e2f3`)


### 2. 0.1.0 deprecated 삭제 (R1)

대상: SwiftUI Adapter `Sources/Pulse/SwiftUI/Preset+SwiftUI.swift`(파일 삭제), `Sources/Pulse/SwiftUI/View+Pulse.swift:79-87`과 문서 주석 `:12`, Preset `Sources/PulseCore/Preset/AnimateEffect.swift:66-68`

건드리지 않을 것: `PulseTarget.swift`(4단계), Description 레이어

완료 조건: `swift build` 종료 코드 0, `swift test` 종료 코드 0, `test ! -e Sources/Pulse/SwiftUI/Preset+SwiftUI.swift && ! git grep -q -F '@available(*, deprecated' -- Sources/PulseCore/Preset Sources/Pulse/SwiftUI/View+Pulse.swift && ! git grep -q -E '///.*properties: \[\.' -- Sources/Pulse/SwiftUI/View+Pulse.swift` 종료 코드 0

- [x] 검사 먼저: 위 마지막 조건이 지금 종료 코드 1인지 확인(`Preset+SwiftUI.swift`가 있고, 세 경로의 `@available(*, deprecated` 4건이 나와요) — 확인: 실패 `1d9e2f3`에 `Preset+SwiftUI.swift`가 있고 `git grep -c -F '@available(*, deprecated'`가 4건(Preset+SwiftUI 2 · View+Pulse 1 · AnimateEffect 1)이라 조건 종료 코드 1 → 통과 지금 조건 종료 코드 0 (`36bfb8e`)
- [x] `Preset+SwiftUI.swift` 삭제 — 확인: `test ! -e Sources/Pulse/SwiftUI/Preset+SwiftUI.swift` 종료 코드 0, `swift build` 종료 코드 0 (`36bfb8e`)
- [x] `AnimateEffect.pulse` 삭제 — 확인: `! git grep -q -F '@available(*, deprecated' -- Sources/PulseCore/Preset` 종료 코드 0, `swift test` 종료 코드 0 (`36bfb8e`)
- [x] `pulseOnAppear(_ initialVisibility:motions:)` 삭제, 문서 주석 `View+Pulse.swift:12`를 가변 인자로 — 확인: `View+Pulse.swift` 문서 주석 `git grep` 종료 코드 1, `swift test` 종료 코드 0 (`36bfb8e`)


### 3. TargetID 문자열 리터럴 (R2)

대상: Description `Sources/PulseCore/Description/Pulse.swift`(`:7-17` 옆에 extension, 문서 주석 `:137,220-221`), 새 `Tests/PulseCoreTests/TargetIDLiteralTests.swift`(`import PulseCore`)

건드리지 않을 것: `PulseSpec.swift`, `Motion.swift`

완료 조건: `swift test --filter "TargetIDLiteralTests|PulseSpecTests"` 종료 코드 0, `sh Scripts/check-core-imports.sh` 종료 코드 0, `git grep -n -E '///.*(properties: \[\.|TargetID\(")' -- Sources/PulseCore/Description/Pulse.swift` 종료 코드 1

- [x] 검사 먼저: `TargetIDLiteralTests` 추가. 지금은 컴파일 실패로 종료 코드 1 — 확인: 실패 `swift test --filter TargetIDLiteralTests` 종료 코드 1(`36bfb8e`에 테스트만 넣어 돌림, `cannot convert value of type 'String' to specified type 'TargetID'`) → 통과 위 필터 종료 코드 0 (`89eaf06`)
  - `let id: TargetID = "hero-card"`
  - `Pulse(target: "hero-card") { AnimateEffect.pop }.target == TargetID("hero-card")`
- [x] `extension TargetID: ExpressibleByStringLiteral` 추가 — 확인: `swift test --filter "MotionSyntaxTests|MotionTests|VariableTests|TargetIDLiteralTests|PulseSpecTests|PulseTargetInitTests|PulseTargetTests|PulseTargetAdapterTests|TargetAPITests"` 종료 코드 0(`TargetIDLiteralTests` · `PulseSpecTests` 포함), `sh Scripts/check-core-imports.sh` 종료 코드 0 (`89eaf06`). `.map(TargetID.init)`이 모호해져 GIF 렌더러를 고쳤어요(D-15)
- [x] 문서 주석 `Pulse.swift:137,220-221`을 새 문법으로 — 확인: `git grep -n -E '///.*(properties: \[\.|TargetID\(")' -- Sources/PulseCore/Description/Pulse.swift` 종료 코드 1 (`89eaf06`)


### 4. PulseTarget init 정리 (R5, R1)

대상: SwiftUI Adapter `Sources/Pulse/SwiftUI/PulseTarget.swift:49-114`, 새 `Tests/PulseTests/PulseTargetInitTests.swift`(`import Pulse`)

건드리지 않을 것: `View+Pulse.swift`, `SwiftUITargetRegistry`

완료 조건: `git grep -c 'public init' -- Sources/Pulse/SwiftUI/PulseTarget.swift` 출력 `Sources/Pulse/SwiftUI/PulseTarget.swift:3`, `swift test --filter "PulseTargetInitTests|PulseTargetTests|PulseTargetAdapterTests|TargetAPITests"` 종료 코드 0

- [x] 검사 먼저: 위 `git grep -c`가 지금 `:5`인지 확인 — 확인: 실패 `git grep -c 'public init' 89eaf06 -- Sources/Pulse/SwiftUI/PulseTarget.swift` 출력 `:5`(종료 코드 0, 5개) → 통과 지금 출력 `Sources/Pulse/SwiftUI/PulseTarget.swift:3`, `swift test --filter PulseTargetInitTests` 종료 코드 0 (`ac06d5b`)
- [x] `PulseTargetInitTests` 추가(바꾸는 동안 회귀를 막아요. 지금 코드에서도 통과해요) — 확인: `swift test --filter "MotionSyntaxTests|MotionTests|VariableTests|TargetIDLiteralTests|PulseSpecTests|PulseTargetInitTests|PulseTargetTests|PulseTargetAdapterTests|TargetAPITests"` 종료 코드 0 (`ac06d5b`)
  - `PulseTarget().values == MotionValues()`
  - `PulseTarget(.hidden).values.opacity == 0`
  - `PulseTarget("hero-card").id == TargetID("hero-card")`
  - `PulseTarget(values: MotionValues(scale: 0.8))`
  - `PulseTarget(id: TargetID("t"))`
- [x] `init(id: String)` 삭제 — 확인: `git grep -c 'public init'` 출력 `:3`, 위 필터 종료 코드 0 (`ac06d5b`)
- [x] `:81`과 `:109`를 `init(id: TargetID? = nil, values: MotionValues = MotionValues())`로 합침 — 확인: `git grep -c 'public init'` 출력 `:3`, 위 필터 종료 코드 0(`PulseTargetInitTests`의 `values:` · `id:` 판 포함) (`ac06d5b`)


### 5. 완료 콜백 정리 (R6)

대상: SwiftUI Adapter `Sources/Pulse/SwiftUI/Pulse+SwiftUI.swift:76-87`과 문서 주석 `:93`, `Sources/Pulse/SwiftUI/Timeline+SwiftUI.swift:20-28`

건드리지 않을 것: `PulsePlayback.swift`

완료 조건: `swift build` 종료 코드 0, `git grep -c -F '@available(*, deprecated' -- Sources/Pulse/SwiftUI/Pulse+SwiftUI.swift Sources/Pulse/SwiftUI/Timeline+SwiftUI.swift` 출력이 파일마다 `:1`

- [x] 검사 먼저: 위 `git grep -c`가 지금 종료 코드 1(0건)인지 확인 — 확인: 실패 `git grep -c -F '@available(*, deprecated' ac06d5b -- …Pulse+SwiftUI.swift …Timeline+SwiftUI.swift` 종료 코드 1(0건) → 통과 지금 파일마다 `:1` (`275222d`)
- [x] 두 `play(completion:)`에 `@available(*, deprecated, message: "play().onCompletion { }을 쓰세요.")` 추가 — 확인: `git grep -c` 파일마다 `:1`, `swift build` 종료 코드 0 (`275222d`)
- [x] 문서 주석 `Pulse+SwiftUI.swift:93`을 가변 인자로 — 확인: `swift build` 종료 코드 0, 6단계 `git grep` 종료 코드 1 (`275222d`)


### 6. README · DocC · 남은 문서 주석 (R9)

대상: `README.md`, `Sources/Pulse/Pulse.docc/Pulse.md` · `GettingStarted.md`, `Sources/PulseCore/PulseCore.docc/PulseCore.md`, 문서 주석 `Sources/Pulse/SwiftUI/PulseTarget+Play.swift:16` · `Sources/Pulse/SwiftUI/Transition+Pulse.swift:37`, Q10이 "네"면 `docs/pulse-motion-system-core-philosophy.md:344-346`

건드리지 않을 것: 1~5단계 파일, `Demo`, 문서 주석 밖의 Swift 코드

완료 조건: `sh Scripts/build-docs.sh .build/docs-site Pulse` 종료 코드 0, `git grep -n -E 'properties: \[\.|TargetID\("|play\(completion:' -- README.md Sources/Pulse/Pulse.docc Sources/PulseCore/PulseCore.docc Sources/Pulse/SwiftUI/PulseTarget+Play.swift Sources/Pulse/SwiftUI/Transition+Pulse.swift` 종료 코드 1

- [x] 검사 먼저: 위 `git grep`이 지금 종료 코드 0(README · DocC 20줄, 문서 주석 2줄)인지 확인 — 확인: 실패 `275222d`에서 `git grep`이 22줄(README · DocC 20 · 문서 주석 2)로 종료 코드 0 → 통과 지금 종료 코드 1 (`2fb4a0e`)
- [x] 리터럴 Property 목록을 가변 인자 `Motion(...)`으로, `TargetID("…")`를 리터럴로 — 확인: 6단계 `git grep` 종료 코드 1, `sh Scripts/build-docs.sh .build/docs-site Pulse` 종료 코드 0 (`2fb4a0e`)
- [x] README:646 완료 콜백 문단을 `play().onCompletion`으로 — 확인: 눈 확인: README를 `gh api markdown`으로 렌더해 헤드리스 Chrome으로 봤어요. `onCompletion` 문단과 코드 · GIF 나란히 배치가 겹치지 않아요 (`2fb4a0e`)
- [x] `properties:` 배열 init은 데이터에서 만드는 예에만 남김 — 확인: 눈 확인: `Motion(properties: list, …)`는 `Motion` 절의 데이터 예 한 곳에만 남았어요. `[MotionProperty]`가 이미 있을 때 쓰는 문장이에요 (`2fb4a0e`)
- [x] README GIF 렌더러(`Tests/PulseTests/ReadmeGIFRenderer.swift`)가 README와 같은 문법을 쓰는지 `swift build --build-tests` 종료 코드 0으로 확인 — 확인: `swift build --build-tests` 종료 코드 0. README GIF에는 `properties:` · `TargetID` 문법이 보이지 않아 다시 만들지 않았어요 (`2fb4a0e`)


### 7. Demo 갱신 (R9)

대상: `Demo/PulseDemo/**`

건드리지 않을 것: `Sources`, `README.md`

완료 조건: demo `xcodebuild` 명령 종료 코드 0, `git grep -n -E 'properties: \[\.|TargetID\("' -- Demo` 종료 코드 1

눈 확인(하지 않음, 데모 앱을 실행하지 않았어요): 데모 Pulse Preview 화면에서 Replay를 누르면 세 카드가 같은 Motion으로 함께 나타나요(`README.md:399-405` GIF 설명).

- [x] 검사 먼저: 위 `git grep`이 지금 종료 코드 0(18줄)인지 확인 — 확인: 실패 `2fb4a0e`에서 `git grep`이 18줄로 종료 코드 0 → 통과 지금 종료 코드 1 (`32307c3`)
- [x] 18줄을 새 문법으로(`PulsePreviewView.swift:132`의 `TargetID(` 포함) — 확인: `git grep -n -E 'properties: \[\.|TargetID\("' -- Demo` 종료 코드 1, demo `xcodebuild` 종료 코드 0이고 deprecated 경고 없음. 여러 줄 배열 15곳 · `[property]` 2곳도 바꿨어요(D-16) (`32307c3`)


### 8. CHANGELOG · SwiftUI 관례 검사 · 통합 확인 (R7, R8, R10)

대상: `CHANGELOG.md`, 새 `Tests/PulseTests/SwiftUIConventionTests.swift`(`import Pulse`)

건드리지 않을 것: 1~7단계 파일

완료 조건: 검증 명령 5개 모두 종료 코드 0, `git grep -n -E 'properties: \[\.|TargetID\("|play\(completion:' -- README.md Demo Sources/Pulse/Pulse.docc Sources/PulseCore/PulseCore.docc` 종료 코드 1, `git grep -n -E '///.*(properties: \[\.|TargetID\("|play\(completion:)' -- 'Sources/**/*.swift'` 종료 코드 1

- [x] 검사 먼저: `git grep -n -F '## 0.3.0' -- CHANGELOG.md`가 지금 종료 코드 1인지 확인 — 확인: 실패 `git grep -n -F '## 0.3.0' -- CHANGELOG.md` 종료 코드 1 → 통과 지금 종료 코드 0 (`995ced2`)
- [x] `SwiftUIConventionTests` 추가(회귀 방지라 지금 코드에서도 통과해요): `.pulse(trigger:)`, `.pulse(.hidden, trigger:, playsOnAppear:, target:)`, `.pulseOnAppear(target:)`, `.transition(.pulse(.slide))`, `.transition(.pulse(insertion:removal:))`, `card.play(.bounce)`, `card.play(.slide)`, Builder 안 `Haptic.impact(.light)`, `.pulseReduceMotion(.always)` — 확인: `swift test --filter SwiftUIConventionTests` 종료 코드 0 (`995ced2`)
- [x] 0.3.0 항목 작성(`추가` · `변경` · `삭제` · `Deprecated`, 0.2.0 → 0.3.0 대응표, `PulseTarget(id: String)`이 리터럴로 다시 컴파일되는 점) — 확인: `git grep -n -F '## 0.3.0' -- CHANGELOG.md` 종료 코드 0. 대응표와 `PulseTarget(id: "이름")` · `TargetID.init` 함수 참조 항목이 있어요. 우회 문법은 `swiftc -typecheck` 종료 코드 0(근거 3 실험 3) (`995ced2`)
- [x] 검증 명령 5개 — 확인: `swift build` 종료 코드 0, `swift test` 종료 코드 0(55개 + 120개), `sh Scripts/check-core-imports.sh` 종료 코드 0, demo `xcodebuild` 종료 코드 0, `sh Scripts/build-docs.sh .build/docs-site Pulse` 종료 코드 0, 8단계 두 `git grep` 종료 코드 1 (`995ced2`)


## 근거 1. 이 저장소 코드 조사 (main 877621c, 2026-12-05)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| 공개 레이어 | 문서와 코드의 레이어 이름이 같아요. 공개 핵심 계층은 `Easing → Motion → Pulse → Timeline`이에요 | `docs/pulse-motion-system-core-philosophy.md:157-184` |
| 제품 · 타깃 | 제품은 `Pulse` 하나, 타깃은 PulseCore · Pulse예요. Pulse가 `@_exported import PulseCore`를 해요 | `Package.swift:10-37`, `Sources/Pulse/Exports.swift:2` |
| `PulseTarget` init | public init 5개(`:56` visibility, `:74` name, `:81` values, `:94` id String(deprecated), `:109` id TargetID) | `Sources/Pulse/SwiftUI/PulseTarget.swift` |
| `Pulse` init | Core `init(target: TargetID, …, motions: [Motion], …)` · Builder 판, Adapter `init(target: PulseTarget, …)` 두 판 | `Pulse.swift:168,192`, `Pulse+SwiftUI.swift:14,41` |
| Target 최소 코드 | 개념 3개(선언, `.pulseTarget`, `play`)와 코드 3줄 | `README.md:411-415` |
| TargetID가 따로 있는 이유 | Core는 SwiftUI를 import하지 않아요. Spec JSON `"target"`과 대응해요. 다른 View에서 같은 이름으로 재생해요(D-5, 같은 ID 여럿이면 모두 같은 값) | `Scripts/check-core-imports.sh`, `PulseSpec.swift:391-426`, 01 스펙 D-5 |
| `.pulse(trigger:)` | `(_ initialVisibility = .visible, trigger:, playsOnAppear = false, target: = nil, @MotionBuilder motions:)`. 안에서 `onChange(of: trigger)`로 재생해요 | `View+Pulse.swift:37-43,133-135` |
| `.pulseOnAppear` | `pulse(trigger: 0, playsOnAppear: true, …)`로 넘겨요 | `View+Pulse.swift:76` |
| 완료 경로 | `onCompletion(_:)`, `await completion`, `Pulse` · `Timeline`의 `play(completion:)`. `PulseTarget.play`에는 `completion:`이 없어요 | `PulsePlayback.swift:61,74`, `Pulse+SwiftUI.swift:85`, `Timeline+SwiftUI.swift:26` |
| `MotionProperty` 정적 생성 | 5종 × (Double · MotionValue) × (from · to) 오버로드 4개 = 20개 | `Motion.swift:181-280` |
| `MotionBuilder` 결과 | `PulseContent`와 `[Motion]` 두 종류. `[Motion]`은 `AnyTransition.pulse(motions:)`가 써요 | `Pulse.swift:86-93`, `Transition+Pulse.swift:41` |
| 0.1.0 deprecated | `AnimateEffect.pulse`, `AnimateEffect.play(on:)`, `AnimateTransition.play(on:)`, `PulseTarget.init(id: String)`, `pulseOnAppear(_:motions:)` | `AnimateEffect.swift:67`, `Preset+SwiftUI.swift:5,15`, `PulseTarget.swift:89`, `View+Pulse.swift:80` |
| 버전 정책 | "1.0 전에는 마이너 버전에서 공개 API가 바뀔 수 있어요", 0.2.0 deprecated 문법은 "다음 마이너 버전에서 지워요" | `CHANGELOG.md:3,7` |
| 이름 고정 | "`AnimateTransition`, `AnimateEffect`, `Variable`, `Haptic`, `Playback`, `Timeline`이라는 이름도 임의로 단순화하지 않습니다." | `docs/pulse-motion-system-core-philosophy.md:876` |
| 공개 계층 추가 금지 | `Cue`, `MotionRecipe`, `SemanticMotion`, Sequence 대체를 공개 핵심 계층에 넣지 않아요 | `philosophy.md:853-871` |
| 철학 문서 예시 | `@PulseTarget(id: "hero-card")`(`:344-346`), `Motion(easing: .spring(.quick)) { TranslateY… }`(`:819-820`, 의사 코드 `:789`) | `docs/pulse-motion-system-core-philosophy.md` |
| 사용 횟수(`git grep -o`) | `@PulseTarget` README 21 · Demo 42 · Tests 9, `.pulseTarget(` 11 · 30 · 13, `Pulse(target:` 15 · 42 · 99, `Motion(` 16 · 37 · 102, `.pulse(trigger:` 15 · 9 · 2, `TargetID(` README 3 · Demo 1 · Tests 114 · PulseCore.docc 1 | 코드 조사 주제 4, 메인 재확인 |
| 문법 갱신 대상 | README · DocC 20줄, Demo 18줄, Sources 문서 주석 8줄(`properties: [.`, `TargetID("`, `play(completion:`) | 메인 `git grep -n -E` 실행 |
| `PublicDSLCompileTests` 범위 | `.pulse(trigger:)`, `.pulseOnAppear`, `.transition(.pulse)`, `card.play(.bounce)`, `Haptic`, `.pulseReduceMotion`을 다루지 않아요 | `Tests/PulseTests/PublicDSLCompileTests.swift:1-106`(검토 확인) |
| 검증 명령 | `swift build`, `swift test`, `check-core-imports.sh`, demo `xcodebuild`, `build-docs.sh` | `ci.yml:24,26,28,39-46`, `docs.yml:26` |

## 근거 2. 웹 조사 (Apple 문서 JSON · 라이브러리 저장소, 2026-12-05)

Apple 문서 HTML은 본문을 못 읽어 `developer.apple.com/tutorials/data/documentation/…json`으로 읽었어요.

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| keyframeAnimator | `keyframeAnimator(initialValue:trigger:content:keyframes:)`, trigger가 바뀌면 재생해요. iOS 17+ | https://developer.apple.com/tutorials/data/documentation/swiftui/view/keyframeanimator(initialvalue:trigger:content:keyframes:).json |
| phaseAnimator | `phaseAnimator(_:trigger:content:animation:)`, trigger마다 다음 phase로 가요. iOS 17+ | https://developer.apple.com/tutorials/data/documentation/swiftui/view/phaseanimator(_:trigger:content:animation:).json |
| withAnimation 완료 | `withAnimation(_:completionCriteria:_:completion:)`, completion은 정확히 한 번이에요. iOS 17+ | https://developer.apple.com/tutorials/data/documentation/swiftui/withanimation(_:completioncriteria:_:completion:).json |
| symbolEffect | `symbolEffect(_:options:value:)`, value가 바뀔 때마다 재생해요. 프리셋은 `.bounce` 같은 static 멤버예요. iOS 17+ | https://developer.apple.com/tutorials/data/documentation/swiftui/view/symboleffect(_:options:value:).json |
| sensoryFeedback | `sensoryFeedback(_:trigger:)`, 햅틱 종류를 값으로 받고 trigger 변화로 재생해요. iOS 17+ · macOS 14+ | https://developer.apple.com/tutorials/data/documentation/swiftui/view/sensoryfeedback(_:trigger:).json |
| Transition 프로토콜 | `body(content:phase:)`, 기본 `.blurReplace` · `.scale` · `.slide` 등, `combined(with:)`. iOS 17+ | https://developer.apple.com/tutorials/data/documentation/swiftui/transition.json |
| Animation 프리셋 | `.smooth`, `.snappy`, `.bouncy` static 멤버 | https://developer.apple.com/tutorials/data/documentation/swiftui/animation/snappy.json |
| matchedGeometryEffect | `@Namespace` + `matchedGeometryEffect(id: some Hashable, in:)`, 2단계예요 | https://developer.apple.com/tutorials/data/documentation/swiftui/view/matchedgeometryeffect(id:in:properties:anchor:issource:).json |
| FocusState | `@FocusState` + `.focused($f, equals:)` + 대입, 3단계예요 | https://developer.apple.com/tutorials/data/documentation/swiftui/view/focused(_:equals:).json |
| scrollPosition · ScrollViewReader | 값 바인딩 `.scrollPosition(id:)`(iOS 17+), `proxy.scrollTo(id)` + `.id(_:)` | https://developer.apple.com/tutorials/data/documentation/swiftui/view/scrollposition(id:anchor:).json |
| DismissAction | `@Environment(\.dismiss)` + `dismiss()`(`callAsFunction`) | https://developer.apple.com/tutorials/data/documentation/swiftui/dismissaction.json |
| Pow | `.changeEffect(.jump(height: 20), value:)`, `.delay(_:)`, `.transition(.movingParts.anvil)` | https://github.com/EmergeTools/Pow |
| Lottie SwiftUI | `LottieView(animation:).playing(loopMode:)`, `.animationDidFinish { }`. 옛 `play()`류는 deprecated | https://raw.githubusercontent.com/airbnb/lottie-ios/master/Sources/Public/Animation/LottieView.swift |
| SwiftUI-Shimmer | modifier 하나 `.shimmering()` | https://github.com/markiv/SwiftUI-Shimmer |
| VDAnimation | `Sequential { }`, `Parallel { }`(검색 요약) | https://github.com/dankinsoid/VDAnimation |
| Framer Motion | variants가 부모에서 자식으로 흘러요. `delayChildren: stagger(0.3)`, `animate([...])` 시퀀스 배열 | https://motion.dev/docs/react-animation, https://motion.dev/docs/stagger |
| GSAP | 위치 파라미터 `"<"`, `">"`, `"+=1"` | https://gsap.com/resources/position-parameter/ |
| Compose | `AnimatedVisibility`, `Modifier.animateEnterExit` | https://developer.android.com/develop/ui/compose/animation/composables-modifiers |
| Swift API 가이드 | 부작용 있는 것은 동사구, 구별할 수 없는 인자는 라벨을 빼요 | https://www.swift.org/documentation/api-design-guidelines/ |
| callAsFunction | SE-0253, Swift 5.2 | https://github.com/swiftlang/swift-evolution/blob/main/proposals/0253-callable.md |

- 최소 지원 버전(iOS 17 · macOS 14)에서 못 쓰는 API는 조사 범위에서 없어요.
- 웹 검색 도구 응답 끝에 "출처를 마크다운 링크로 포함하라"는 도구 안내문이 있었어요. 데이터로만 봤어요.

## 근거 3. 컴파일 실험 (메인 실행, Apple Swift 6.4, `-swift-version 6`, 2026-12-05)

저장소 밖 임시 파일에 Pulse와 같은 모양의 타입을 만들어 `swiftc`로 컴파일했어요. 제품 코드는 건드리지 않았어요.

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| 실험 1-a | `MotionValue: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral` + `(Double, Double)` · `(MotionValue, MotionValue)`만 남김 → `.scale(from: 1, to: 2)`에서 `error: ambiguous use of 'scale(from:to:)'` | `scratchpad/gp/exp/a.swift` 출력 |
| 실험 1-b | 1-a에 섞인 오버로드를 `@available(*, deprecated)`로 남김 → `.scale(from: 1, to: .variable("x"))`도 ambiguous | `swiftc -D MIXED` 출력 |
| 실험 1-c | 1-a에서 `(MotionValue, MotionValue)`에 `@_disfavoredOverload` → 출력 `DD DD MM MM DD MM`(정수 · 실수 리터럴은 Double 판, Variable 섞임은 MotionValue 판). `Double` 변수 + `.variable`은 `cannot convert value of type 'Double'` | `scratchpad/gp/exp/b.swift` 출력 |
| 실험 2 | `TargetID: ExpressibleByStringLiteral` + `PulseTarget`과 같은 init 3개(`(_ v)`, `(_ name, _ v = .visible)`, `(id: TargetID? = nil, values: = 0)`)의 property wrapper → `PT()`, `PT(.hidden)`, `PT("hero")`, `PT(id: "x")`, `PT(values: 3)`, `@PT var a`, `@PT(.hidden)`, `@PT("hero")`, `@PT(id: "x")`, `Pulse(target: "hero")`, `Pulse(target: PT)` 모두 컴파일 · 실행. 출력 `uuid uuid hero x uuid uuid hero x` / `hero hero` | `scratchpad/gp/exp/c.swift` 출력 |
| 실험 1 · 2의 가변 인자 | `Motion(.scale(from: 1, to: 1.1), .scale(from: 0, to: 1))`과 `Motion(properties: [...])`가 함께 컴파일돼요(실험 1-c 출력 `2 1`) | `b.swift` 출력 |
| 실험 3 | 구현 뒤(`995ced2`) 빌드한 `PulseCore`로 `swiftc -typecheck -I .build/out/Products/Debug tid.swift`. `names.map { TargetID($0) }`와 `let b: [TargetID] = ["a", "b"]`는 종료 코드 0, `["a"].map(TargetID.init)`은 `error: ambiguous use of 'init'` | `scratchpad/tid.swift` 출력 |

## 진행과 이력

### 구현 기록 (`995ced2`, 2026-12-05)

기준: main `877621c` → `feat/0.3.0-api-simplification` `995ced2`. 커밋 8개, 1~8단계 모두예요.

![API 단순화 아키텍처 변경(실제)](images/api-simplification-arch.svg)

```text
범례: + 추가   ~ 변경   - 삭제   (그대로) 바꾸지 않고 씀   지운 멤버는 [-…-]

테스트 · 문서 · 데모                       + 새 테스트 4개  MotionSyntax · TargetIDLiteral · PulseTargetInit · SwiftUIConvention
                                           ~ ReadmeGIFRenderer  .map(TargetID.init) → 리터럴 배열
                                           ~ README · DocC · CHANGELOG  새 문법 · 설치 0.3.0 · 0.3.0 항목 · 철학 문서 예시
                                           ~ PulseDemo 11파일  properties: [ ] → 나열 · TargetID 리터럴
SwiftUI Adapter Pulse                      ~ PulseTarget  public init 5개 → 3개 · [-init(id: String)-]
                                           ~ Pulse+SwiftUI · Timeline+SwiftUI  play(completion:) deprecated
                                           ~ View+Pulse  [-pulseOnAppear(_ initialVisibility:)-]
                                           - Preset+SwiftUI  [-AnimateEffect.play(on:)-] · [-AnimateTransition.play(on:)-]
                                           ~ PulseTarget+Play · Transition+Pulse  문서 주석만 새 문법으로
Compiler / Evaluator / Playback PulseCore  (그대로) PulsePlayback  onCompletion · await completion 그대로
Haptic / Spec PulseCore                    (그대로) PulseSpec  schemaVersion 1 · target 문자열 그대로
Preset PulseCore                           ~ AnimateEffect  [-pulse (0.1.0 문법)-]
Description PulseCore                      ~ TargetID · Pulse  + ExpressibleByStringLiteral · Pulse 문서 주석
                                           ~ Motion  + init(_ properties: MotionProperty..., …)
                                           (그대로) MotionProperty  정적 생성 20개 그대로
```

| 레이어 | 추가 | 변경 | 삭제 |
| --- | --- | --- | --- |
| 테스트 | `Tests/PulseCoreTests/MotionSyntaxTests.swift`, `Tests/PulseCoreTests/TargetIDLiteralTests.swift`, `Tests/PulseTests/PulseTargetInitTests.swift`, `Tests/PulseTests/SwiftUIConventionTests.swift` | `Tests/PulseTests/ReadmeGIFRenderer.swift` | — |
| 문서 | — | `README.md`, `CHANGELOG.md`, `Sources/Pulse/Pulse.docc/GettingStarted.md`, `Sources/PulseCore/PulseCore.docc/PulseCore.md`, `docs/pulse-motion-system-core-philosophy.md` | — |
| 데모 | — | `Demo/PulseDemo/PulseDemo/App/EasingPreviewComponents.swift`, `Demo/PulseDemo/PulseDemo/Spike/SpikeScenarioViews.swift`, `Demo/PulseDemo/PulseDemo/View/EasingCatalogView.swift`, `Demo/PulseDemo/PulseDemo/View/MotionFeaturesView.swift`, `Demo/PulseDemo/PulseDemo/View/PulsePreviewView.swift`, `Demo/PulseDemo/PulseDemo/View/PulseTargetInitialStateView.swift`, `Demo/PulseDemo/PulseDemo/View/ReadmeConceptView.swift`, `Demo/PulseDemo/PulseDemo/View/ReadmeTutorialView.swift`, `Demo/PulseDemo/PulseDemo/View/SuccessTimelineView.swift`, `Demo/PulseDemo/PulseDemo/View/TimelinePreviewView.swift`, `Demo/PulseDemo/PulseDemo/View/TransitionPresetView.swift` | — |
| SwiftUI Adapter (Pulse) | — | `Sources/Pulse/SwiftUI/PulseTarget.swift`, `Sources/Pulse/SwiftUI/Pulse+SwiftUI.swift`, `Sources/Pulse/SwiftUI/Timeline+SwiftUI.swift`, `Sources/Pulse/SwiftUI/View+Pulse.swift`, `Sources/Pulse/SwiftUI/PulseTarget+Play.swift`, `Sources/Pulse/SwiftUI/Transition+Pulse.swift` | `Sources/Pulse/SwiftUI/Preset+SwiftUI.swift` |
| Preset (PulseCore) | — | `Sources/PulseCore/Preset/AnimateEffect.swift` | — |
| Description (PulseCore) | — | `Sources/PulseCore/Description/Motion.swift`, `Sources/PulseCore/Description/Pulse.swift` | — |
| Compiler / Evaluator / Playback, Haptic / Spec | 바뀌지 않음 | | |

계획 밖 변경:

| 파일 | 이유 | 결정 번호 |
| --- | --- | --- |
| `Tests/PulseTests/ReadmeGIFRenderer.swift` | `.map(TargetID.init)`이 리터럴 init과 겹쳐 모호해져 `[TargetID]` 리터럴 배열로 바꿨어요 | D-15 |
| `CHANGELOG.md`의 `TargetID.init` 함수 참조 항목 | 위 소스 호환 변화를 옮기는 법과 함께 적었어요 | D-15 |

- 바꾸지 않고 쓴 타입: `PulsePlayback`(`onCompletion` · `await completion`), `PulseSpec`(schemaVersion 1, `"target"` 문자열), `MotionProperty`(정적 생성 20개).
- 연동한 것: 없음. 외부 API나 다른 저장소와 맞춘 값이 없어요.
- 검증 결과(`995ced2`, 이번 응답): `swift build` 0, `swift test` 0(55개 + 120개), `sh Scripts/check-core-imports.sh` 0, demo `xcodebuild` 0, `sh Scripts/build-docs.sh .build/docs-site Pulse` 0, 8단계 두 `git grep` 1.
- 범위에서 뺀 것: `MotionValue` 리터럴(D-5), `easing:` 평평하게 만들기(D-9), `Transition` 프로토콜 이전(D-11).
- 안과 달라진 점: GIF 렌더러를 고쳤어요(D-15). Demo는 18줄이 아니라 11개 파일 52줄 추가 · 82줄 삭제예요(D-16). README 설치 버전을 올렸어요(D-17). `PulseTarget+Play` · `Transition+Pulse`는 안에서 "그대로"였지만 문서 주석만 바뀌어 변경으로 그렸어요.

### 진행 기록

- 2026-12-05: 조사 2건을 띄웠어요. 코드 조사(gp-research-code · sonnet · high)와 웹 조사(gp-research-web · sonnet · high)예요. 다른 앱 조사는 띄우지 않았어요(기준 앱 없음, 비교 대상 라이브러리는 웹 조사에 포함).
- 2026-12-05: 계획(gp-plan · opus · high)을 세웠어요.
- 2026-12-05: 컴파일 실험(근거 3)을 했어요. 계획의 `MotionValue` 리터럴과 섞인 오버로드 삭제안을 "안 함"(D-5)으로 바꿨어요.
- 2026-12-05: 검토(gp-review · opus · high)를 받았어요. 판정은 `어긋남 10 · 애매 11 · 대조 못 함 4`예요.
- 2026-12-05: 검토: 어긋남 10건 중 10건 반영. 애매 11건 중 9건을 반영했어요. 반영한 것은 SwiftUI 대조표, 문서 주석 단계 배치, `TargetID(` 수치 기준 통일, SE-0213, R7 비고, `Q4` 신설 등이에요. 남은 2건(Q5와 P-A 충돌, 3→7단계 demo 깨짐)은 D-5로 대상이 없어졌어요.
- 2026-12-05: 승인받았어요("승인 추천대로가고 이대로 한브랜치로 0.3.0준비를 모두 진행후 머지후 배포해"). 브랜치 `feat/0.3.0-api-simplification`을 main `877621c`에서 땄어요.
- 2026-12-05: 화면 확인: 헤드리스 Chrome으로 `tech-spec.html`을 찍어 카드 4개가 2×2로 보이고 글자가 넘치거나 겹치지 않는 것, 아키텍처 그림(안)의 상자와 라벨이 읽히는 것을 봤어요. 2 · 8단계 완료 조건이 Preset 정의 코드(`properties: [.`)에 걸리지 않도록 문서 주석(`///`)만 보게 고쳤어요.
- 2026-12-05: 1~8단계를 구현하고 검증했어요(`1d9e2f3`~`995ced2`). 검증 명령 5개 모두 종료 코드 0이에요. 화면 확인: README 렌더를 헤드리스 Chrome으로 봤어요. 데모 앱 눈 확인은 하지 않았어요.

### 버전 히스토리

| 날짜 | 내용 |
| --- | --- |
| 2026-12-05 | 처음 작성(조사 · 계획 · 검토 반영) |
| 2026-12-05 | 승인: Q1~Q11 추천 채택, D-14(한 브랜치 · 머지 · 배포) 추가 |
| 2026-12-05 | 구현 완료(8/8): 체크리스트 확인 근거, 구현 기록, D-15~D-17, 근거 3 실험 3 추가 |
