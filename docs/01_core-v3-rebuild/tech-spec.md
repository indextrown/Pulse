# Pulse Core v3 다시 짓기

- 프로젝트: Pulse (Swift Package · iOS 17 · macOS 14 · Swift 6)
- 브랜치: `feat/core-v3-rebuild` (main `fa95f6e`에서 땀)
- 상태: 구현 완료 (단계 8/8, `7225644`, 2026-12-05)
- 작성일: 2026-12-03
- 출처: 사용자 요청(2026-12-03) "이거 구현하다가 말았는데 pr 머지하고 다시 방향성 찾아줄래? 전체로그보면 막 우회하는 코드들도 많고 그런데 다시 다 뜯어고쳐도 괜찮으니 기획을 다시하고 docs 에 기획만들자" · 이전 방향 문서 `docs/core-v3-tech-spec.html`
- 같은 내용: `tech-spec.html` · https://claude.ai/artifact/AFSzxEsUCeCQfaDxNcFt7H

Pulse의 재생 코어를 "시간은 값이다"(`sample(plan, t)`) 모델 하나로 다시 지어요. 그러면서 Legacy · Runtime V2 두 런타임, 최초 진입 우회 코드, P1에서 생긴 연결 코드를 한 번에 걷어내요. 공개 DSL의 선언 문법(Easing → Motion → Pulse → Timeline, `@PulseTarget`, `.pulseTarget`)은 그대로 둬요.

## 한눈에 보기: 고칠 문제 · 방향 · 진행 · 경계

main `fa95f6e` 기준이에요.

### ① 고칠 문제: 재생 경로 두 개와 우회 · 연결 코드가 함께 쌓였어요

![① 고칠 문제: 재생 경로 두 개와 우회 · 연결 코드가 함께 쌓였어요](images/overview-1.svg)

```text
main fa95f6e의 재생 경로 두 개
  Legacy (라이브러리 기본)   MotionPlaybackSession · Barrier, Task.sleep으로 Motion 경계 대기
  Runtime V2 (데모 v2)       Runtime/ 1,281줄 · Gate, PULSE_RUNTIME=v2
  Pulse/SwiftUI 1,831줄
최초 진입 정책이 세 번 뒤집혔어요
  A 전환 끝 → B 다음 프레임 → C 전환 시작
P1이 남긴 연결 코드
  PulseTargetBinding · CompiledPlaybackPlan → MotionPlan
  PlaybackRuntimeSelector · package로 연 API
```

- 라이브러리 기본 런타임은 Legacy예요(`PlaybackRuntimeMode.swift:53-58`). 데모 scheme만 `PULSE_RUNTIME=v2`로 V2를 써요(`PulseDemo.xcscheme:55`).
- 최초 진입 문제를 UIKit 상태 추측(전환 끝, 다음 프레임, 전환 시작)으로 세 번 막았어요(v3 02절).
- P1은 두 런타임을 살려 둔 채 모듈을 나눠서 연결 코드가 새로 생겼어요(`Pulse.swift:44-62`, `MotionPlan.swift:5-7`).

### ② 방향: sample(plan, t) · TimelineView · 원점 규칙 B는 그대로 둬요

![② 방향: sample(plan, t) · TimelineView · 원점 규칙 B는 그대로 둬요](images/overview-2.svg)

```text
TimelineView 프레임 → OriginRule: 25ms 이하 × 2 → t = 0
                      (모든 Target이 시작 상태로 그려진 뒤 · 상한 250ms)
                    → t 누적: 한 프레임 최대 33.3ms (같은 프레임 묶기 2ms)
                    → sample(plan, t) → MotionValues
pause · seek · progress는 t를 만드는 방법만 달라요
대안 비교: CustomAnimation은 seek 없음, KeyframeTimeline은 SwiftUI 전용
스파이크 통과: Push · Zoom · Sheet · Tab · 조건부 삽입
```

- 다시 짜도 방향은 바꾸지 않아요. 바꿀 대상은 진행 방식이에요(D-1, D-2).
- `CustomAnimation`과 `KeyframeAnimator`에는 밖에서 진행도를 조회하거나 seek하는 API가 없어요(근거 2).
- 원점 규칙 B는 상수 5개로 된 휴리스틱이에요. 실기기 확인이 정성 평가뿐이라 수치 확정은 별도 성능 스펙으로 넘겨요(Q10).

### ③ 진행: 순수 Core를 먼저 만들고 교체는 한 번에 해요

![③ 진행: 순수 Core를 먼저 만들고 교체는 한 번에 해요](images/overview-3.svg)

```text
[1 Evaluator] [2 Playback] [3 Coordinator]   ← PulseCore만 바꿔요. Pulse 모듈은 그대로예요
        ↓
[4 새 Adapter 연결 + Runtime 14개 파일 · 우회 코드 삭제]
        ↓
[5 CompiledPlaybackPlan · PulseTargetBinding 0건]
        ↓
[6 데모] [7 문서] [8 실기기 5개]
```

- 1~3단계는 새 파일만 더해요. 런타임이 둘 이상 동시에 도는 기간이 없어요(D-3).
- 4단계 한 커밋에서 Sources 22개 파일(2,311줄)과 런타임 테스트 10개 파일을 지워요. 완료 조건은 데모 빌드와 Simulator 눈 확인이에요.

### ④ 경계: 이번 범위에서 안 하는 것

![④ 경계: 이번 범위에서 안 하는 것](images/overview-4.svg)

```text
[Haptic · Variable]          철학 문서 기능, 별도 테크 스펙
[Replay 이어가기]             v3.0은 처음부터 다시 재생
[codex/feat/#15 병합]        보관만 해요
[120Hz 수치 · 50 Target]     별도 성능 스펙 (Q10)
[전환 뒤 시작 옵션]           Q3: 범위에서 빼기로 정함
```

- 전환이 끝난 뒤 시작하는 옵션은 UIKit 전환 추적을 다시 들여오므로 추천하지 않아요(Q3).
- 원점 상수의 120Hz 수치, 250ms 상한 빈도, Target 50개 성능, 단일 프레임 공급원 실험은 Instruments 계측이 필요해 별도 스펙으로 나눠요(Q10).

## 요약

Pulse 재생 코어를 `sample(plan, t)` 하나로 다시 짓고, 두 런타임과 우회 · 연결 코드를 걷어내는 기획이에요.

지금 상태: P1(PulseCore 타깃 분리, PR #24)은 2026-12-03에 main `fa95f6e`로 머지됐어요. `feat/core-v3-rebuild`에 1~7단계(Evaluator, Playback · 원점 규칙, PlaybackCoordinator, SwiftUI Adapter 교체와 기존 런타임 삭제, Core 한 표현 정리, 데모 정리, 문서)가 커밋됐어요(`6d29e3d`). `swift test` 93개(Pulse 28 + PulseCore 65)의 종료 코드가 0이고, `Scripts/check-core-imports.sh`는 `Sources/` 금지 문자열까지 검사해 종료 코드 0이에요. 재생 경로는 `TimelineView` 샘플링 하나이고, Compiler는 `MotionPlan` 하나만 출력해요. `PulseTargetBinding`과 `CompiledPlaybackPlan`은 `Sources/` · `Tests/`에 0건이고, `makeSchedule()`은 다시 public이에요(Q12). 데모 scheme에는 `PULSE_RUNTIME`이 없고, Spike 다섯 시나리오는 Pulse API로 재생해요. README는 `play()`가 돌려주는 `PulsePlayback`을, troubleshooting 문서는 원점 규칙 B를 설명하고, runtime-v2 문서는 `docs/archive/runtime-v2/`에 있어요. 8단계에서 전체 명령, Simulator와 실기기(iPhone 15 Pro Max · iOS 26.3) Release 다섯 시나리오 눈 확인, 저전력 모드 Push 확인을 마쳤어요. 남은 검증은 "확인 못 한 것" 표와 Q10 별도 스펙에 있어요.

### 범위

| 구분 | 내용 |
| --- | --- |
| 한다 | PulseCore에 Evaluator(Bezier · Spring · `sample`), Playback(원점 규칙 B · pause · seek · progress), PlaybackCoordinator를 더해요 |
| 한다 | SwiftUI Adapter를 Target별 `TimelineView(.animation(paused:))` 샘플링으로 바꿔요 |
| 한다 | Legacy · V2 런타임과 최초 진입 우회 코드를 지워요 |
| 한다 | 연결 코드를 지워요: `PulseTargetBinding`, `CompiledPlaybackPlan`과 `MotionPlan` 이중 표현, 임시로 `package`로 연 API |
| 한다 | 데모 · README · 문서를 정리하고 실기기 다섯 시나리오를 눈으로 확인해요 |
| 안 한다 | Haptic, Variable |
| 안 한다 | 재생 중 Replay를 현재 값에서 이어가기. v3.0은 처음부터 다시 재생해요 |
| 안 한다 | codex/feat/#15 병합 |
| 한다 | Spring 잔여 진동 허용과 같은 Property 이어받기(Q2), `PulsePlayback` 한 타입(Q5), Spike 다섯 시나리오 화면 유지(Q7), 기존 문서 대체 표시와 archive 이동(Q9) |
| 안 한다 | 이슈 재구성(Q8)과 단계마다 PR(Q11). 로컬 브랜치에 단계마다 커밋해요(D-12) |
| 안 한다 | 전환이 끝난 뒤 시작하는 옵션(Q3) |
| 안 한다 | 원점 상수 수치 확정, 50 Target 성능, 단일 프레임 공급원(CADisplayLink) 비교 실험. 별도 테크 스펙으로 다뤄요(Q10) |

### 남은 결정

없음. 2026-12-03 승인 때 Q2 · Q3 · Q5 · Q7~Q11의 추천을, 2026-12-04에 Q12 · Q13의 추천을 채택했어요(결정과 질문 표).

### 확인 못 한 것

| 무엇 | 왜 못 했나 | 영향 받는 곳 | 확인할 방법 |
| --- | --- | --- | --- |
| `TimelineView` `context.date`가 실제 표시 시각인지 | 문서는 "스케줄의 date"라고만 해요 | R4, R7, D-2 | 8단계 화면 캡처는 45~58fps라 표시 시각을 판단하지 못했어요. Q10 별도 스펙(Instruments) |
| 같은 화면 갱신에서 여러 `TimelineView`가 같은 date를 받는지 | 공식 언급이 없어요 | R4(2ms 묶기) | 8단계 실기기에서 카드와 액션 상자가 같은 프레임에 나타났지만, date 값 자체는 재지 않았어요. Q10 별도 스펙 |
| `.animation` 스케줄의 `cadence`와 `minimumInterval: nil`일 때 실제 간격 | 문서에 없어요 | R4, R7 | Q10 별도 스펙(Instruments) |
| 화면 갱신이 30Hz가 되면 25ms 기준을 못 넘어 매번 250ms 상한으로 시작하는지 | 저전력 모드(사용자가 켰다고 알려 줌)의 iPhone 15 Pro Max에서는 프레임 간격이 16~17ms로 남아 30Hz 상태를 재현하지 못했어요. 열 상태는 확인하지 않았어요 | R4, D-2 | Q10 별도 스펙(30Hz 고정 기기 · 열 상태) |
| 재생 중(paused가 아닐 때) `TimelineView`가 같은 화면의 다른 애니메이션을 떨리게 하는지 | 실기기 iOS 17 · 18 포럼 보고가 있고 Apple 답이 없어요 | R7, R13 | 8단계 녹화에서 시스템 전환이 끊겨 보인 곳은 없었지만, 캡처 프레임률로는 120Hz 떨림을 판단할 수 없어요. Q10 별도 스펙 |
| 120Hz · 가변 주사율에서 25ms 기준, 250ms 상한 빈도, 50 Target 비용 | 스파이크 2차 결과가 정성 평가뿐이에요 | D-2, R13 | Q10 별도 스펙 |
| iOS 26.0 · 26.1의 zoom 전환 회귀가 Zoom 시나리오에 주는 영향 | 8단계는 iOS 26.3 한 대에서만 확인했어요(그 기기에서는 정상) | R13 | iOS 26.0 · 26.1 기기에서 Zoom 시나리오 |
| 데모 앱이 iPhone ProMotion에서 120Hz로 그리는지 | 데모 Info에 `CADisableMinimumFrameDurationOnPhone`이 없어 60Hz로 묶였을 수 있어요(확인 안 한 기억이에요). 화면 캡처도 60fps를 넘지 않아요 | D-2, R13 | Q10 별도 스펙(Instruments) |
| macOS `TimelineView` 프레임 특성 | 스파이크는 iOS만 확인했어요 | R7 | macOS에서 재생하는 화면을 녹화해 봐요. Spike 화면은 iOS 18 이상이고 원점 로그(`SpikeLog`)는 6단계에서 지웠어요 |

## 개념 정리

| 개념 | 한 줄 뜻 | 이 기능에서 왜 필요한가 | 자세한 곳 |
| --- | --- | --- | --- |
| 시간은 값 (`sample`) | `sample(plan, t) → [TargetID: MotionValues]`. 재생 · pause · seek는 t를 만드는 방법만 달라요 | 시계를 하나로 만들고 pause · seek · progress를 가능하게 해요 | v3 05 · 13절 |
| Segment | Target별 (start, length, motion, declarationIndex). 같은 Target 안에서는 구간이 겹치지 않아요 | Evaluator와 Playback의 유일한 입력이에요 | `MotionPlan.swift:8-34` |
| settleDuration | Spring 잔여 진동까지 포함한 끝 시각. `duration` 이상이에요 | finished 판정 기준이에요 | v3 12절, Q2 |
| 원점 규칙 B | 모든 마운트된 Target이 시작 상태로 그려진 뒤 25ms 이하 프레임 간격이 2번 이어지는 프레임을 t = 0으로 잡아요. 250ms가 지나면 무조건 시작해요 | onAppear나 Task가 아니라 실제로 화면이 움직이기 시작한 시점을 원점으로 삼아요 | v3 07절, 근거 1 |
| 정착 시간 (`settlingTime`) | 끝값과의 차이가 계속 0.001 아래인 첫 시각. medium 0.484초, large 0.797초, basic 0.735초예요. SwiftUI `settlingDuration`(0.616 · 0.987 · 0.800초)은 이보다 넉넉한 추정값이에요 | `settleDuration`과 finished 판정이 실제로 멈춘 시점에 맞아요 | D-9, 근거 4 |
| 같은 프레임 묶기 | 직전 프레임과 2ms 이내면 같은 프레임으로 봐요 | 스파이크에서 Target마다 `TimelineView` date가 수백 µs씩 다르게 관찰됐어요(공식 보장은 없어요, 확인 못 한 것 참고) | v3 14절, `fa95f6e`의 `SpikeEngine.swift:296` |
| 시간 누적 상한 | 원점 뒤 프레임 간격을 33.3ms로 잘라 더해요 | 프레임이 끊겨도 애니메이션을 건너뛰지 않아요 | v3 09절 |
| 재생 슬롯 | TargetID마다 소유 재생 하나. 최신 요청이 이겨요 | Lease · Generation · Registry를 대체해요 | v3 05 · 15절 |
| restingValues | 소유자가 없을 때 그리는 값. `.hidden`이면 opacity 0으로 시작해요 | Barrier 숨김 레이어를 대체해요 | v3 16 · 19절 |
| 우회 코드 | 최초 진입 시점을 UIKit 상태나 DisplayLink 대기로 맞추려고 넣은 코드(Barrier, Gate, FrameBoundaryProvider, Readiness) | 4단계에서 지울 대상이에요 | 근거 1 |
| 연결 코드 | 두 런타임이나 두 모듈을 동시에 살리려고 넣은 코드(`PulseTargetBinding`, `MotionPlan.init(_ compiledPlan:)`, `PlaybackRuntimeSelector`) | 4 · 5단계에서 지웠어요 | 근거 1 |

## 요구사항과 동작

| 번호 | 조건 | 결과 | 예외 · 비고 | 결정 |
| --- | --- | --- | --- | --- |
| R1 | Bezier 토큰(ease, out, expo, back)을 x로 평가해요 | Newton 8회, 수렴하지 않으면 이분법으로 1e-6까지 좁혀 y를 구해요. 101개 x에서 참조 구현과 오차 1e-4 이하, 끝점 0과 1은 정확히 일치해요 | 제어점은 `Easing+SwiftUI.swift:28-37`에서 Core `Easing`으로 옮겨요 | D-1 |
| R2 | Spring 6토큰을 평가해요 | 질량 1, ω₀ = 2π/duration, ζ = 1 − bounce. SwiftUI `Spring.value`와 1ms 간격 오차 1e-3 이하예요. 정착 시간(끝값과의 차이가 계속 0.001 아래인 첫 시각) 뒤로는 SwiftUI 곡선도 끝값과 0.001 안에 머물고, 정착 시간은 SwiftUI `settlingDuration` 이하예요 | 토큰 bounce가 모두 0 이상이라 음수 분기는 만들지 않아요. 구간 밖 정착은 Q2 | D-1, D-9 |
| R3 | `sample(plan, t)`를 불러요 | t가 nil이거나 첫 start보다 앞이면 첫 Segment의 시작값이에요. 그 뒤로는 start ≤ t인 Segment를 시간순으로 적용하고, 같은 Property는 나중 Segment가 덮어요 | Bezier는 elapsed를 length에서 잘라요. Spring은 정착까지 계속 계산해요 | D-1 |
| R4 | 재생이 armed 상태에서 프레임이 들어와요 | 모든 마운트된 Target이 그려진 뒤 25ms 이하 간격이 2번 이어지면 그 프레임이 t = 0이에요. 250ms가 지나면 무조건 시작해요. 2ms 이내 프레임은 같은 프레임으로 묶어요 | 원점 전에 언마운트된 Target은 required에서 빼요. 상수 5개는 `OriginRule` 값 하나에 기본값으로 모아요 | D-2 |
| R5 | 원점 뒤 프레임이 진행되거나 사용자가 조작해요 | elapsed += min(delta, 33.3ms). pause 동안의 시간은 더하지 않아요. 원점 전 seek는 보관했다가 원점에서 적용해요. progress = min(elapsed / duration, 1). elapsed ≥ settleDuration이면 finished예요 | 상태는 armed, running, paused, finished, cancelled 5개예요 | D-2, D-6 |
| R6 | 같은 Target을 다시 재생해요 | 최신 요청이 Target 슬롯을 가져가요. 이전 재생은 다음 프레임부터 그 Target을 샘플링하지 않고, 남은 Target이 없으면 cancelled예요. Replay 100회 뒤 남는 재생은 0개예요 | 소유자가 없는 Target은 마지막 샘플(restingValues)을 유지해요 | D-6 |
| R7 | `.pulseTarget`이 붙은 View를 그려요 | Target마다 `TimelineView(.animation(paused:))`를 두고 재생 중이 아니면 paused예요. `.hidden`이면 첫 body가 opacity 0이에요 | Gate · Barrier · DisplayLink는 쓰지 않아요. SwiftUI가 관찰하는 값(재생 상태)은 body 안에서 바꾸지 않고 다음 런루프로 미뤄요(v3 14절). Push 중 동작은 Q3 | D-1 |
| R8 | 사용자가 `play()`를 불러요 | 선언 문법은 그대로예요. `@discardableResult`로 `PulsePlayback`을 돌려줘요. `PulseTarget.cancel()`과 `isPlaying`은 슬롯 소유자에게 맡겨요. `TargetID`로 만든 Pulse도 마운트된 Target이 있으면 재생돼요 | `PulsePlayer`는 지워요. 같은 TargetID가 둘 이상 마운트되면 모두 같은 값으로 그려요 | D-4, D-5 |
| R9 | `Sources/`를 검사해요 | v3 19절 금지 문자열(transitionCoordinator, keyWindow, CADisplayLink, RunLoop.main.perform, DispatchQueue.main.asyncAfter, Task.sleep, PlaybackRuntimeSelector, UIDesignRequiresCompatibility, import UIKit)과 `PulseTargetBinding`이 0건이에요 | 테스트 코드는 검사하지 않아요 | D-8, D-5 |
| R10 | Compiler가 선언을 컴파일해요 | `MotionPlan` 하나만 출력하고 `CompiledPlaybackPlan`은 없어요. 정렬 · 충돌 규칙, 오류 타입, Golden 값은 그대로예요. `PulseSchedule` · `TimelineSchedule`은 MotionPlan에서 만들어요 | Pulse 모듈이 쓰는 `MotionPlan` · compile 진입점은 `package`로 남아요 | D-7, D-4 |
| R11 | 데모를 실행해요 | scheme에 `PULSE_RUNTIME`이 없어요. TimelinePreviewView 제목 translateY가 16이에요. Spike 화면은 Q7대로 처리해요 | SpikeTools는 8단계 녹화 분석에 쓰므로 남겨요 | Q7 |
| R12 | README와 docs를 읽어요 | README가 `play()`의 `PulsePlayback` 반환과 `PulsePlayer` 제거를 설명하고, `README.md:291`의 "TargetID로 만든 Pulse는 직접 재생할 수 없다"는 문장이 없어요. troubleshooting 문서는 원점 규칙 B를 설명해요 | 기존 문서 처리는 Q9 | Q9 |
| R13 | iPhone 15 Pro Max에서 Release로 Push, Zoom, Sheet, Tab, 조건부 삽입을 실행해요 | 완성 상태가 깜빡이지 않아요. 시작 상태가 1프레임 이상 보여요. 같은 원점의 Target은 같은 프레임에 출발해요. Replay와 첫 진입의 곡선이 같아요 | 수치 계측은 Q10 | D-2 |

## 구현 설계

![Pulse Core v3 다시 짓기 아키텍처 변경(안)](images/core-v3-rebuild-arch-plan.svg)

```text
범례 (안): + 추가   ~ 변경   - 삭제   (그대로) 바꾸지 않고 씀   지운 멤버는 [-…-]

데모 · 스크립트        ~ PulseDemo.xcscheme  [-PULSE_RUNTIME=v2-]
                       ~ SpikeScenarioViews  다섯 시나리오를 Pulse API로
                       - SpikeEngine  [-SpikePlayback · SpikeEasing-]
                       ~ TimelinePreviewView  제목 translateY 8 → 16
                       ~ check-core-imports.sh  Sources/ 금지 문자열 검사
테스트                 + EvaluatorTests  Bezier 4토큰 × 101점, sample
                       + SpringContractTests  SwiftUI Spring.value 대조
                       + OriginRuleTests  Fixture 6개 원점
                       + PulseTargetAdapterTests  .hidden 첫 body opacity 0
                       - 런타임 테스트 10개 파일  [-PresentationGateTests 외 9개-]
Pulse SwiftUI Adapter  ~ Pulse+SwiftUI · Timeline+SwiftUI  play() → PulsePlayback · [-legacy / runtimeV2 분기-]
                       ~ PulseTarget  cancel · isPlaying → 슬롯 소유자
                       ~ PulseTargetModifier  TimelineView(.animation(paused:)) · [-숨김 레이어 · .task 대기-]
                       ~ SwiftUITargetStore  id · restingValues만 · [-activeSession · activeLease-]
                       ~ SwiftUITargetRegistry  TargetID → Store · [-PulseTargetBinding 조회-]
                       ~ Easing+SwiftUI  제어점을 Core Easing에서 읽음
                       - PulsePlayer · MotionPlaybackSession  [-Legacy 재생 경로-]
                       - PulseInitialPresentationBarrier  [-keyWindow · transitionCoordinator-]
                       - SwiftUIPresentationGate  [-FrameBoundaryProvider · MountToken-]
                       - SwiftUIRenderer  [-경계 쓰기 + withAnimation-]
Pulse Runtime          - Runtime/ 14개 파일  [-PlaybackRuntime(PlaybackRuntimeV2.swift)-] · [-Scheduler · Lease · Selector-]
PulseCore Playback     + PlaybackCoordinator  TargetID별 슬롯 하나
                       + PulsePlayback  상태 5개 · pause · resume · seek · progress
                       + OriginRule  25ms × 2 · 250ms · 33.3ms · 2ms
PulseCore Evaluator    + MotionPlan+Sample  sample(plan, t) · settleDuration
                       + CubicBezier  Newton 8회 + 이분법 1e-6
                       + SpringCurve  ω₀ = 2π/duration, ζ = 1 − bounce
PulseCore Compiler     ~ PlaybackPlanCompiler  MotionPlan 직접 출력
                       ~ MotionPlan  [-init(_ compiledPlan:)-]
                       - CompiledPlaybackPlan  [-CompiledMotion · PlaybackStartBatch-]
                       ~ PulseSchedule · TimelineSchedule  MotionPlan에서 만듦
PulseCore Description  ~ Pulse  [-PulseTargetBinding · binding-]
                       ~ Easing  Bezier 제어점 · Spring bounce
                       ~ MotionValues  interpolating(_:progress:)
PulseCore Preset       바뀌지 않음

흐름: SpikeScenarioViews → Pulse+SwiftUI · Timeline+SwiftUI(play()), Pulse+SwiftUI · Timeline+SwiftUI → SwiftUITargetRegistry(마운트 Target), Pulse+SwiftUI · Timeline+SwiftUI → PlaybackCoordinator(start), PulseTargetModifier → PlaybackCoordinator(owner), PulseTargetModifier → PulsePlayback(values), PulsePlayback → OriginRule(원점 판정), PulsePlayback → MotionPlan+Sample(sample), MotionPlan+Sample → CubicBezier(y(x)), MotionPlan+Sample → SpringCurve(x(t)), PulseSchedule · TimelineSchedule → MotionPlan(투영)
```

### 레이어별로 둘 것

기준 커밋은 main `fa95f6e`예요.

| 레이어 | 추가 | 변경 | 그대로 씀 |
| --- | --- | --- | --- |
| 데모 · 스크립트 | — | `PulseDemo.xcscheme`(:55 `PULSE_RUNTIME` 삭제), `TimelinePreviewView.swift:34`(translateY 8 → 16), `SpikeScenarioViews`(Q7), `Scripts/check-core-imports.sh:8-14`(금지 문자열 추가) | `Benchmarks/PulseRuntimeBaseline`(`makeSchedule()`), SpikeTools |
| 테스트 | PulseCoreTests: `EvaluatorTests`, `OriginRuleTests`, `PulsePlaybackTests`, `PlaybackCoordinatorTests`. PulseTests: `SpringContractTests`, `PulseTargetAdapterTests` | `PublicDSLCompileTests`(PulsePlayer 줄), `PulseTests.swift`(PulsePlayer 테스트), `RuntimeContractTests`(런타임 테스트 3개), `PulseTargetTests`(준비 장벽 테스트, :232 TargetID 재생 테스트), `MotionPlanTests`(:74-86 binding 테스트), `PlaybackPlanCompilerTests`, `TimelineConflictValidatorTests` | PulseCoreTests 나머지 |
| Pulse: SwiftUI Adapter | — | `View+PulseTarget.swift`(:22 `PulseTargetModifier`를 TimelineView 샘플링으로), `PulseTarget`, `SwiftUITargetStore`, `SwiftUITargetRegistry`, `Pulse+SwiftUI`, `Timeline+SwiftUI`, `Easing+SwiftUI` | `Motion+SwiftUI`, `MotionValues+SwiftUI` |
| Pulse: SwiftUI Adapter (삭제) | — | `PulsePlayer`, `MotionPlaybackSession`, `PulseInitialPresentationBarrier`, `SwiftUIPresentationGate`, `SwiftUIFrameBoundaryProvider`, `TargetMountToken`, `SwiftUIRenderer`, 루트 `PlaybackRuntime.swift` | — |
| Pulse: Runtime | — | 폴더 전체 삭제(14개 파일, 1,281줄) | — |
| PulseCore: Playback | `PulsePlayback`, `OriginRule`, `PlaybackCoordinator` | — | — |
| PulseCore: Evaluator | `CubicBezier`, `SpringCurve`, `MotionPlan+Sample` | — | — |
| PulseCore: Compiler | — | `PlaybackPlanCompiler`(MotionPlan 직접 출력), `MotionPlan`(:43-55 변환기 삭제), `TimelineConflictValidator`(Segment 입력), `PulseSchedule` · `TimelineSchedule`(MotionPlan에서 만듦). 삭제: `CompiledPlaybackPlan` | `MotionValidator`, `MotionDurationResolver` |
| PulseCore: Description | — | `Pulse`(:44-62 binding 삭제), `Easing`(제어점 · bounce 수치), `MotionValues`(`interpolating(_:progress:)`) | `Timeline`, `TargetID`, `MotionBuilder` |
| PulseCore: Preset | — | — | `AnimateTransition` |

### 우회 · 연결 코드 처리

| 대상 | 지금 위치 | 처리 단계 | 대체 수단 |
| --- | --- | --- | --- |
| `PulseInitialPresentationBarrier` (138줄) | `Pulse/SwiftUI` | 4 삭제 | 원점 규칙 B |
| Legacy 숨김 레이어와 `.task` 대기 | `View+PulseTarget.swift:36-41`, `:59-78` | 4 재작성 | restingValues(`.hidden`이면 opacity 0) |
| Gate · FrameBoundaryProvider · TargetMountToken · PlaybackReadiness | `Pulse/SwiftUI`, `Pulse/Runtime` | 4 삭제 | `PulsePlayback`의 presented ⊇ required |
| `MotionPlaybackSession`(Task.sleep), `PulsePlayer`, `PlaybackRuntime.swift` | `Pulse/SwiftUI`, `Pulse` 루트 | 4 삭제 | `PulsePlayback` |
| `PlaybackRuntimeSelector`와 분기 | `PlaybackRuntimeMode.swift`, `Pulse+SwiftUI.swift:50-64`, `Timeline+SwiftUI.swift:55-62`, `PulseTarget.swift:153-155` | 4 삭제 | 단일 경로 |
| Runtime 나머지(Session, Registry, Scheduler, Lease, Binding, Clock) | `Pulse/Runtime` | 4 삭제 | `PlaybackCoordinator` |
| Store의 두 런타임 필드 | `SwiftUITargetStore.swift:23-45` | 4 재작성 | Store는 id와 restingValues만 |
| Registry의 토큰 조회 | `SwiftUITargetRegistry.swift:10-18` | 4 재작성 | TargetID 조회 |
| `PulseTargetBinding`, `Pulse.binding` | `Pulse.swift:44-62` | 5 삭제 | 없음(Adapter는 4단계부터 쓰지 않아요) |
| `CompiledPlaybackPlan` → `MotionPlan` 변환 | `MotionPlan.swift:5-7`, `:43-55` | 5 삭제 | Compiler가 MotionPlan을 직접 출력 |
| `package`로 연 Compiler 타입(CompiledMotion, `Duration.timeInterval` 등) | `PulseCore/Compiler` | 5 정리 | 남는 `package`는 Adapter SPI와 D-13의 예외(D-4) |
| Easing 수치 중복 | `Easing+SwiftUI.swift:28-63`, `SpikeEngine.swift:140-150` | 1 Core로 이동, 6 Spike 정리 | Core `Easing` |
| scheme `PULSE_RUNTIME=v2` | `PulseDemo.xcscheme:55` | 6 삭제 | — |
| 데모 translateY 16 → 6(지금 8) | `TimelinePreviewView.swift:34` | 6 원복(16) | — |
| `@_exported import PulseCore` | `Exports.swift:2` | 유지 | — |
| `SwiftUIContainerTransitionProvider`, Liquid Glass 진단 데모 | codex/feat/#15(미병합) | 병합 안 함 | — |

### 데이터 · API · 상태 설계

**모듈 경계(D-4, D-13)**: PulseCore와 Pulse 두 타깃을 유지해요. `package`는 Pulse 모듈이 쓰는 SPI에만 남겨요. 남는 Adapter SPI는 `MotionPlan`(`init(tracks:duration:)` · `targetIDs` · `compile`), `PlaybackDefinitionSnapshot`(`init(pulse:)` · `init(timeline:)`), `PulsePlayback`의 `init` · `values(for:frame:)` · `isFrameDriving` · `onStateChange`, `PlaybackCoordinator`(`init` · `start` · `owner(of:)` · `release`), `OriginRule`(`start`의 기본값 타입), `Easing.Bezier.controlPoints` · `Easing.Spring.bounce`예요. PulseTests가 이미 읽는 `SpringCurve`(SwiftUI 대조)와 `PulsePlayback.targets` · `required`도 `package`로 남겨요(D-13). `Pulse.makeSchedule()` · `Timeline.makeSchedule()`은 public이에요(Q12).

**공개 재생 핸들(D-6)**: `PulsePlayback` 한 타입이 상태 머신이자 공개 핸들이에요.

| 멤버 | 공개 범위 | 동작 |
| --- | --- | --- |
| `state` | public | armed · running · paused · finished · cancelled |
| `progress` | public | min(elapsed / duration, 1) |
| `pause()` · `resume()` | public | armed · running에서 멈추고 멈췄던 상태로 돌아가요. 멈춘 시간은 더하지 않아요 |
| `seek(to:)` | public | elapsed = progress × duration. 원점 전이면 보관했다가 원점에서 적용해요. finished · cancelled에서는 무시해요 |
| `cancel()` | public | cancelled로 바꾸고 마지막 샘플을 restingValues로 남겨요 |
| `values(for:frame:)` | package | Adapter가 프레임마다 불러요. 원점 전에는 시작값을 돌려줘요 |
| `frame(target:timestamp:)` | internal | `values(for:frame:)` 안에서 시각을 진행해요. 원점 전 `frame`은 `nil`이에요 |
| `release(_:)` | internal | `PlaybackCoordinator`가 불러요. Target을 빼요. 원점 전이면 required에서도 빠지고, 모두 빠지면 cancelled예요 |
| `onStateChange` · `isFrameDriving` | package | 상태가 바뀔 때 부르는 콜백과 프레임 공급 여부예요. Adapter가 body 밖으로 미뤄 관찰 값을 갱신해요(D-10) |

**소유권(R6)**: `PlaybackCoordinator`는 MainActor에 격리된 객체 하나예요. `start(_:mounted:)`가 Plan의 모든 Target 슬롯을 새 `PulsePlayback`으로 바꾸고, Adapter는 프레임마다 `owner(of:)`를 물어요. 오래된 재생이 값을 쓰는 경로 자체가 없어서 Generation · Lease 검사가 필요 없어요.

**Target 찾기(D-5)**: `Pulse`는 `target: TargetID`와 `motions`만 가져요. Adapter의 `SwiftUITargetRegistry`가 TargetID로 마운트된 Store를 찾아요. 이름 없는 `PulseTarget`은 UUID로 ID를 만들어서 서로 겹치지 않아요(`PulseTarget.swift:64-80`).

## 결정과 질문

### 결정

| 번호 | 결정 | 이유 | 정한 사람 · 날짜 | 반영한 곳 |
| --- | --- | --- | --- | --- |
| D-1 | 시간 모델(`sample(plan, t)`)과 렌더러(Target별 `TimelineView` 샘플링)는 유지해요 | (채택) TimelineView 샘플링: 스파이크 다섯 시나리오 통과, pause · seek · progress 가능. / CustomAnimation 위임: 밖에서 progress 조회 · seek API가 없고, `time` 원점과 같은 프레임 출발 여부를 확인 못 했어요. / KeyframeTimeline: `value(time:)`로 샘플링은 되지만 SwiftUI 전용이라 Foundation만 쓰는 Core에 둘 수 없어요. / CADisplayLink 단일 공급: 2ms 묶기는 없앨 수 있지만 스파이크에서 검증하지 않았고 금지 문자열과 충돌해요(Q10에서 실험) | 사용자 · 2026-10-24(v3 스파이크 채택), 이 스펙에서 유지 | R1~R3, R7 |
| D-2 | 원점 규칙 B를 유지해요. 상수 5개(25ms, 2회, 250ms, 33.3ms, 2ms)는 `OriginRule` 값 하나에 기본값으로 모으고, v3 18절 Fixture 6개로 고정해요 | 규칙 B는 프레임 간격 안정을 표시 시작의 대리 신호로 쓰는 휴리스틱이고, 조건부 삽입에서는 약 160ms 늦어요. / 규칙 A(다음 프레임): Sheet t=136ms에서 실패, Zoom 앞부분 손실. / UIKit 전환 추적: 정책 A → B → C로 세 번 뒤집힌 방식이에요. 다섯 시나리오를 모두 통과한 것은 B뿐이에요 | 사용자 · 2026-10-24(v3 스파이크 채택), 이 스펙에서 유지 | R4, R5, R13 |
| D-3 | 진행 방식: 순수 Core 1~3단계 → 4단계에서 새 Adapter 연결과 기존 런타임 · 우회 코드 삭제를 한 번에 → 5~8단계 정리 | (채택) 런타임이 둘 이상 동시에 도는 기간과 새 연결 코드가 없고, 4단계 완료 조건이 데모 빌드라 main 데모가 깨지는 기간도 없어요. 대신 4단계가 커요(Sources 22개 파일 2,311줄, 테스트 10개 파일 삭제). / 병행 후 제거(v3 P2~P6): P4~P5 사이에 세 런타임이 공존하고 연결 코드가 P5까지 남아요. / 먼저 걷어내기: 새 Adapter가 들어올 때까지 데모와 PulseTests 빌드가 깨져요 | 사용자 · 2026-12-03(Q1 답) | 개발 체크리스트 |
| D-4 | PulseCore · Pulse 두 타깃과 `@_exported import PulseCore`를 유지하고, `package`는 Adapter SPI에만 남겨요 | (추천) 두 타깃: 철학 문서 성공 기준 6번(Core는 SwiftUI · UIKit 비의존)을 import 검사로 지키고, 사용자는 `import Pulse`만 써요. / 한 타깃: `package`와 `@_exported`가 사라지지만 Core 경계를 폴더 규칙에만 맡겨요. / 전부 public: 공개 API가 내부 타입으로 오염돼요 | 사용자 · 2026-12-03(승인 때 추천 채택) | R8, R10, 5단계 |
| D-5 | `PulseTargetBinding`을 지우고 TargetID로 Target을 찾아요. 같은 ID가 둘 이상 마운트되면 모두 같은 값으로 그리고, ambiguousTarget · unboundTarget 오류는 없애요 | (채택) Pulse가 순수 값이 되고 Registry의 토큰 조회가 사라져요. / 토큰 유지: ambiguousTarget 계약은 지키지만 연결 코드가 Core에 남아요 | 사용자 · 2026-12-03(Q4 답) | R8, R9, 4 · 5단계 |
| D-6 | `PulsePlayback` 한 타입이 재생 상태 머신이자 공개 핸들이에요 | (추천) 같은 재생을 두 표현으로 들지 않아요. / v3 방식(내부 Playback + 공개 래퍼): 공개면은 깔끔하지만 상태를 두 타입이 나눠 들어요 | 사용자 · 2026-12-03(승인 때 추천 채택, Q5) | R5, R6, 2단계 |
| D-7 | Compiler는 `MotionPlan`만 출력하고, `PulseSchedule` · `TimelineSchedule`은 MotionPlan에서 만든 공개 결과로 남겨요. `CompiledPlaybackPlan`만 지워요 | (채택) README의 시간표 기능, 오류 계약 테스트(`RuntimeContractTests`), Benchmarks가 그대로 돌아요. / 삭제(v3 17절): 오류 계약을 다른 공개 진입점으로 옮겨야 해요 | 사용자 · 2026-12-03(Q6 답) | R10, 5단계 |
| D-8 | 제거 확인은 `Scripts/check-core-imports.sh`를 늘려 `Sources/` 전체 금지 문자열 검사를 더해요 | (추천) 검증 명령이 하나로 유지돼요. / 새 스크립트: 이름은 맞지만 검증 명령이 늘어나요 | 사용자 · 2026-12-03(승인 때 추천 채택) | R9, 4단계 |
| D-9 | Spring 정착 시간은 실제 곡선 기준(끝값과의 차이가 계속 0.001 아래인 첫 시각)으로 계산하고, SwiftUI 대조는 "정착 시간 뒤 SwiftUI 곡선이 0.001 안에 머묾 · 정착 시간 ≤ SwiftUI `settlingDuration`"으로 검사해요 | (채택) 곡선은 6토큰 모두 SwiftUI와 1e-3 안으로 같지만, SwiftUI `settlingDuration`은 실제 곡선보다 길어서(medium 0.616 vs 실측 0.484초) ±10% 조건이 반동 토큰에서 성립하지 않아요. / SwiftUI 값 따르기: 수식 원문이 없어 역으로 맞춘 근사식이 필요하고 멈춘 뒤에도 최대 약 0.2초 프레임을 더 돌려요 | 사용자 · 2026-12-04 | R2, 1단계, SpringContractTests |
| D-10 | `PulsePlayback`은 관찰 가능 타입이 아니라 `onStateChange` 콜백과 `isFrameDriving`을 package로 내놓고, SwiftUI 관찰 값은 Adapter가 가져요 | (채택) PulseCore import 검사가 `Observation`을 막아요(`Scripts/check-core-imports.sh`), 그래서 `@Observable`을 Core에 둘 수 없어요. / Adapter에서 프레임마다 상태 폴링: body 안에서 관찰 값을 바꾸게 돼 v3 14절 제약과 어긋나요 | 메인 · 2026-12-04(2단계 구현) | 2 · 4단계, 데이터 · API 설계 |
| D-11 | SwiftUI Adapter의 공개 동작: `PulseTarget.values`는 마지막으로 그린 값이고 SwiftUI가 관찰하지 않아요. `PulseTarget.cancel()`은 그 Target만 재생에서 빼요. `isPlaying`은 armed · running일 때 참이에요. 마운트된 Target이 하나도 없을 때 `play()`하면 프레임이 오지 않아 armed로 남고 슬롯을 쥐어요(그 ID의 View가 마운트되면 시작해요) | (채택) 값은 `TimelineView` body가 프레임마다 쓰므로 관찰하면 body 안에서 관찰 값을 바꾸게 돼요(v3 14절). cancel은 이전 계약("아직 적용하지 않은 Motion을 취소합니다")처럼 그 Target만 멈춰요. / 재생 전체 cancel: 같은 Timeline의 다른 Target까지 멈춰요. / 마운트 없는 play 거절: R8의 TargetID 재생과 `onAppear` 순서에 기대게 돼요 | 메인 · 2026-12-04(4단계 구현) | R7, R8, 4단계 |
| D-12 | 이슈 재구성과 단계별 PR은 하지 않고, 로컬 브랜치 `feat/core-v3-rebuild`에 단계마다 구현 · 스펙 커밋을 나눠 남겨요(push 없음). Q8 · Q11의 실행 방식을 대체해요 | (채택) 사용자가 커밋 방식으로 "브랜치만 만들고 커밋"을 골랐어요. / 단계마다 이슈 · PR: 저장소 관례이지만 사용자가 고르지 않았어요 | 사용자 · 2026-12-04 | 범위, 개발 체크리스트 |
| D-13 | PulseCore `package` 정리(D-4)에서 PulseTests가 이미 읽는 `SpringCurve`와 `PulsePlayback.targets` · `required`는 `package`로 남겨요. `PlaybackDefinitionSnapshot`의 case 값 타입(`PulseDefinitionSnapshot`, `TimelineDefinitionSnapshot`)은 타입만 `package`예요 | (채택) 5단계의 "건드리지 않을 것: PulseTests"와 D-4가 부딪혀서 PulseTests를 고치지 않는 쪽을 골랐어요. 남긴 멤버는 package라 공개면과 동작은 같아요. package enum의 case 값은 package 이상이어야 해요(근거 5). / PulseTests에 `@testable import PulseCore`를 더해 테스트용 SPI까지 internal로: Adapter SPI만 남지만 5단계 대상 밖인 PulseTests를 고쳐야 해요 | 메인 · 2026-12-04(5단계 구현), 사용자 확인 2026-12-04 | 5단계, 데이터 · API 설계 |
| D-14 | 7단계 `대상:`에 `Demo/PulseDemo/SpikeTools/README.md`를 더하고, `건드리지 않을 것: Demo`에서 이 파일만 빼요 | (채택) 6단계에서 `SpikeLog`를 지워 README의 "로그" 절이 없는 로그를 안내하고, 첫 줄은 Q9로 대체 표시가 붙는 `docs/core-v3-tech-spec.html`을 가리켜요. 8단계 녹화 분석이 이 README를 써요. / 그대로 두기: 8단계에서 잘못된 안내를 따르게 돼요 | 사용자 · 2026-12-04(Q13 답) | 7단계 |

### 질문

| 번호 | 질문 | 추천 | 이유 | 답 |
| --- | --- | --- | --- | --- |
| Q1 | 진행 방식을 "순수 Core → 한 번에 교체 → 정리"로 할까요? | 네 | 런타임 공존과 새 연결 코드가 없어요 | 네 (2026-12-03) → D-3 |
| Q2 | Spring이 할당 구간을 넘어 정착할 때 끝값으로 스냅하지 않고 잔여 진동을 허용할까요? 다음 Segment가 같은 Property면 그 시점 값에서 이어받아요 | 네 (v3 08절 권장안) | 1단계 `sample`과 `settleDuration` 계산이 여기에 달려 있어요 | 네 · 승인 때 추천 채택 (2026-12-03) |
| Q3 | Push 중 콘텐츠 애니메이션을 "그려지는 즉시"(전환과 겹침) 시작하고, 전환 뒤 시작 옵션은 이번 범위에서 뺄까요? | 네 (v3 08절 권장안) | 규칙 B는 전환이 움직이기 시작하는 시점을 원점으로 잡아요. 전환 뒤 옵션은 UIKit 추적을 다시 들여와요 | 네 · 승인 때 추천 채택 (2026-12-03) |
| Q4 | `PulseTargetBinding`을 지우고 TargetID로 Target을 찾을까요? | 네 | Pulse가 순수 값이 돼요 | 네 (2026-12-03) → D-5 |
| Q5 | 공개 핸들 `PulsePlayback`을 상태 머신 자체로 만들고 내부 Playback 타입은 두지 않을까요? | 네 | 같은 재생을 두 표현으로 들지 않아요(D-6) | 네 · 승인 때 추천 채택 (2026-12-03) |
| Q6 | `PulseSchedule` · `TimelineSchedule`을 MotionPlan에서 만들어 남길까요? | 네 | README 기능과 오류 계약이 그대로 돌아요 | 네 (2026-12-03) → D-7 |
| Q7 | Spike는 `SpikeScenarioViews` 다섯 시나리오만 Pulse API로 옮겨 시각 회귀 화면으로 남기고 `SpikeEngine` · `SpikeLog`는 지울까요? SpikeTools는 남겨요 | 네 | 8단계 실기기 확인에 다섯 시나리오 화면이 필요해요. `SpikeEngine`은 Easing 수치를 복제해 써요 | 네 · 승인 때 추천 채택 (2026-12-03) |
| Q8 | 열린 이슈 #19~#23은 이 테크 스펙 링크를 남기고 닫은 뒤, 체크리스트 단계마다 새 이슈를 만들까요? | 네 | 기존 이슈는 병행 개발(P2~P6) 기준이라 새 단계와 범위가 맞지 않아요 | 네 · 승인 때 추천 채택 (2026-12-03) → 실행은 D-12로 대체 |
| Q9 | `docs/core-v3-tech-spec.html` 첫 줄에 "대체됨: docs/01_core-v3-rebuild/tech-spec.md"를 적어 이력으로 두고, `core-runtime-redesign-plan.md` · `core-runtime-baseline.md` · `core-runtime-wbs/`는 `docs/archive/runtime-v2/`로 옮길까요? | 네 | v3의 진단(00~08절)은 이 스펙의 근거로 남아요 | 네 · 승인 때 추천 채택 (2026-12-03) |
| Q10 | 원점 상수의 120Hz 수치 확정, 250ms 상한 빈도, 50 Target 성능, 단일 프레임 공급원(CADisplayLink) 비교 실험을 별도 테크 스펙으로 뺄까요? | 네 | 넣으면 9단계 이상이 돼요. Instruments 계측이라 완료 조건도 명령과 달라요 | 네 · 승인 때 추천 채택 (2026-12-03) |
| Q11 | 단계마다 PR 하나로 하고, 4단계 PR은 Simulator 눈 확인을, 8단계는 실기기 눈 확인을 머지 조건으로 할까요? | 네 | 저장소 관례(이슈 · PR마다 한 단계)를 따르면서 큰 4단계만 화면으로 확인해요 | 네 · 승인 때 추천 채택 (2026-12-03) → 실행은 D-12로 대체 |
| Q12 | P1(`fa95f6e`)에서 `package`가 된 `Pulse.makeSchedule()` · `Timeline.makeSchedule()`을 P1 전(`8f30bb1`)처럼 public으로 되돌릴까요? 아니면 package로 두고 7단계에서 README의 시간표 설명(`README.md:280-320`)을 고칠까요? | public으로 되돌려요 | README와 D-7("README의 시간표 기능이 그대로 돌아요")이 사용자 API로 안내하는데, 지금은 패키지 밖에서 부를 수 없어요. 공개 타입 `PulseSchedule` · `TimelineSchedule`도 만들 방법이 없어요 | public으로 되돌려요 · 추천 채택 (2026-12-04, "네, 추천대로") → `87ea06d` |
| Q13 | `Demo/PulseDemo/SpikeTools/README.md`를 7단계 대상에 넣어 "로그" 절(지운 `SpikeLog`의 `Pulse.Spike` 로그)과 이전 문서 링크(`docs/core-v3-tech-spec.html` 07절)를 고칠까요? 7단계 `건드리지 않을 것: Demo`에서 이 파일만 빼요 | 네 | README가 없는 로그를 안내하고, 8단계 실기기 녹화 분석에 이 README를 써요 | 네 · 추천 채택 (2026-12-04, "네, 추천대로") → D-14 |

## 개발 체크리스트

검증 명령: `swift build` (2026-12-03 메인 실행 확인), `swift test` (README.md:424), `sh Scripts/check-core-imports.sh` (Scripts/check-core-imports.sh:1-3), `xcodebuild -project Demo/PulseDemo/PulseDemo.xcodeproj -scheme PulseDemo -configuration Release -destination 'platform=iOS Simulator,id=<iPhone 16 Pro Max 기기 id>' CODE_SIGNING_ALLOWED=NO build` (docs/archive/runtime-v2/core-runtime-baseline.md:109-117. 이 기기의 iPhone 16 Pro Max는 iOS 18.3뿐이라 `name=…,OS=26.0` 대신 `xcrun simctl list devices`의 id로 지정해요, 2026-12-04 메인 실행 확인)

### 1. Evaluator: Bezier · Spring · sample (R1, R2, R3)

대상: PulseCore/Evaluator `CubicBezier.swift` · `SpringCurve.swift` · `MotionPlan+Sample.swift`(새 파일), Description `Easing.swift` · `Motion.swift`(MotionValues), Pulse `Easing+SwiftUI.swift`, 테스트 `EvaluatorTests`(PulseCoreTests) · `SpringContractTests`(PulseTests)

건드리지 않을 것: Compiler의 `MotionPlan.swift`(`settleDuration`은 Evaluator extension의 계산 프로퍼티로 둬요), `Pulse/Runtime`, 나머지 `Pulse/SwiftUI`, 데모

완료 조건: `swift test --filter EvaluatorTests` 종료 코드 0, `swift test --filter SpringContractTests` 종료 코드 0

- [x] 검사 먼저: `EvaluatorTests`(Bezier 4토큰 × 101점 오차 1e-4, 끝점 일치, R3 sample 규칙)와 `SpringContractTests`(6토큰 × 1ms 오차 1e-3, 정착 시간 뒤 SwiftUI 곡선 0.001 안 · `settlingDuration` 이하, D-9)를 추가해요. 지금은 타입이 없어 실패해야 해요 — 확인: 실패 `swift test --filter EvaluatorTests` 종료 코드 1(`MotionPlan`에 `sample` 없음 등 컴파일 오류), `swift test --filter SpringContractTests` 종료 코드 1(D-9 전 ±10% 조건이 medium · large에서 실패) → 통과 두 명령 모두 종료 코드 0 (`7cd53e8`)
- [x] Bezier 제어점과 Spring bounce 수치를 Core `Easing`으로 옮기고 `Easing+SwiftUI`가 그 값을 읽게 해요 — 확인: `swift test --filter SpringContractTests` 종료 코드 0(`swiftUIAnimationUsesCoreValues`) (`7cd53e8`)
- [x] `MotionValues.interpolating(_:progress:)`를 더해요. progress는 0~1을 넘을 수 있어요 — 확인: `swift test --filter EvaluatorTests` 종료 코드 0(`interpolatingAllowsOvershoot`) (`7cd53e8`)
- [x] `CubicBezier`, `SpringCurve`(ζ < 1과 ζ = 1 해석해, settlingTime)를 더해요 — 확인: `swift test --filter EvaluatorTests` 종료 코드 0, `swift test --filter SpringContractTests` 종료 코드 0 (`7cd53e8`)
- [x] `sample(plan, t)`와 `settleDuration`을 더해요. 정착 처리는 Q2 답을 따라요 — 확인: `swift test --filter EvaluatorTests` 종료 코드 0(`springKeepsResidualOscillationAfterLength`, `nextSegmentContinuesFromResidualValue`) (`7cd53e8`)

### 2. Playback · 원점 규칙 (R4, R5)

대상: PulseCore/Playback `OriginRule.swift` · `PulsePlayback.swift`(새 파일), 테스트 `OriginRuleTests` · `PulsePlaybackTests`

건드리지 않을 것: Evaluator(1단계 파일), Compiler, Description, Pulse 모듈 전체

완료 조건: `swift test --filter "OriginRuleTests|PulsePlaybackTests"` 종료 코드 0

- [x] 검사 먼저: v3 18절 Fixture 6개(원점 Push 58.8, Zoom 226.0, Sheet 275.7, Tab 84.1, 조건부 삽입 186.3, 상한 300)와 pause 시간 미반영, 원점 전 seek, 33.3ms 상한, 원점 전 언마운트 테스트를 추가해요. 지금은 실패해야 해요 — 확인: 실패 `swift test --filter "OriginRuleTests|PulsePlaybackTests"` 종료 코드 1(`PulsePlayback` 없음) → 통과 종료 코드 0, 16개 (`2e9c5bb`)
- [x] 상수 5개를 기본값으로 둔 `OriginRule` 값 타입을 더해요 — 확인: `swift test --filter "OriginRuleTests|PulsePlaybackTests"` 종료 코드 0(`defaultConstants`) (`2e9c5bb`)
- [x] `PulsePlayback`에 상태 5개, 프레임 입력(package), pause · resume · seek · progress · cancel을 더해요. 모양은 Q5 답을 따라요 — 확인: `swift test --filter "OriginRuleTests|PulsePlaybackTests"` 종료 코드 0 (`2e9c5bb`)
- [x] Target 놓기(release)와 모든 Target을 잃으면 cancelled가 되는 동작도 이 단계에서 넣어요. 3단계가 `PulsePlayback.swift`를 다시 고치지 않게 하려는 거예요 — 확인: `swift test --filter "OriginRuleTests|PulsePlaybackTests"` 종료 코드 0(`releasingAllTargetsCancels`, `releasedTargetLeavesRequired`) (`2e9c5bb`)

### 3. PlaybackCoordinator (R6)

대상: PulseCore/Playback `PlaybackCoordinator.swift`(새 파일), 테스트 `PlaybackCoordinatorTests`

건드리지 않을 것: `PulsePlayback.swift` · `OriginRule.swift`(2단계), Pulse 모듈

완료 조건: `swift test --filter PlaybackCoordinatorTests` 종료 코드 0

- [x] 검사 먼저: Replay하면 이전 재생이 슬롯을 잃음, 일부 Target만 겹치는 두 Timeline, Replay 100회 뒤 남는 재생 0개를 테스트해요. 지금은 실패해야 해요 — 확인: 실패 `swift test --filter PlaybackCoordinatorTests` 종료 코드 1(`PlaybackCoordinator` 없음) → 통과 종료 코드 0, 5개. 100회 테스트는 이전 재생 99개가 메모리에서 사라지고 슬롯을 가진 재생이 최신 1개, 놓은 뒤 0개인지 봐요 (`c6dfdb4`)
- [x] `start(_:mounted:)`, `owner(of:)`, `release(_:)`를 더해요 — 확인: `swift test --filter PlaybackCoordinatorTests` 종료 코드 0 (`c6dfdb4`)

### 4. SwiftUI Adapter 교체와 기존 런타임 · 우회 코드 삭제 (R7, R8, R9)

대상: `Pulse/SwiftUI`(`Easing+SwiftUI` · `Motion+SwiftUI` · `MotionValues+SwiftUI` 제외), `Pulse/Runtime`(삭제), `Pulse/PlaybackRuntime.swift`(삭제), `Scripts/check-core-imports.sh`, PulseTests(런타임 테스트 10개 파일 삭제, `PulseTargetAdapterTests` 추가, `PublicDSLCompileTests` · `PulseTests.swift` · `RuntimeContractTests` · `PulseTargetTests` 수정)

건드리지 않을 것: PulseCore 전체(`Pulse.swift`의 binding은 5단계에서 지워요. API를 바꿔야 하면 해당 단계로 돌아가 고쳐요), PulseCoreTests, 데모, docs

완료 조건: `sh Scripts/check-core-imports.sh && swift build && swift test` 종료 코드 0, 데모 `xcodebuild … build` 종료 코드 0

눈 확인: iPhone 16 Pro Max Simulator에서 Timeline Preview로 Push하면 제목이 시작 상태로 먼저 보이고, 그다음 재생돼요

눈 확인 결과(2026-12-04, iPhone 16 Pro Max · iOS 18.3 Simulator, Debug, `simctl io recordVideo`): Push 첫 프레임에서 제목은 아래로 약 7pt(시작값 8pt) 내려간 흐린 상태였고, 약 10프레임 동안 0pt로 올라오며 밝아졌어요. 완성 상태가 먼저 보인 프레임은 없었어요. 카드와 Stagger 항목도 시작 상태(투명 · 작게)에서 차례로 재생됐어요. 시스템 Push 페이드와 겹쳐 첫 프레임의 Opacity 값은 잴 수 없었어요(Q3대로 전환과 겹쳐 시작해요). 녹화는 화면이 바뀐 프레임만 남겨서, 첫 녹화 프레임 앞에 시작값(8pt · Opacity 0) 프레임이 있었는지는 확인하지 못했어요. 8단계 실기기 녹화에서 다시 봐요. Replay 직후 스크린샷에서는 Stagger 항목이 시작 상태(보이지 않음)로 돌아갔고, 끝난 뒤 모두 보였어요.

- [x] 검사 먼저: `check-core-imports.sh`에 `Sources/` 금지 문자열(transitionCoordinator, keyWindow, CADisplayLink, RunLoop.main.perform, DispatchQueue.main.asyncAfter, Task.sleep, PlaybackRuntimeSelector, UIDesignRequiresCompatibility, import UIKit)을 더해요. 지금은 종료 코드 1이어야 해요 — 확인: 실패 `sh Scripts/check-core-imports.sh` 종료 코드 1(8개 파일 20줄: Barrier 11, FrameBoundaryProvider 3, PlaybackRuntimeMode · MotionPlaybackSession · PulsePlayer · Pulse+SwiftUI · Timeline+SwiftUI · View+PulseTarget 1씩) → 통과 종료 코드 0 (`3720d9b`)
- [x] 검사 먼저: `PulseTargetAdapterTests`(`.hidden` 첫 body opacity 0, `play()`가 `PulsePlayback` 반환, 마운트 안 된 Target은 required에서 빠짐, TargetID로 만든 Pulse 재생)를 추가해요. 지금은 실패해야 해요 — 확인: 실패 `swift build --build-tests` 종료 코드 1(`play()`가 Void라 `required` · `state` 없음, `coordinator` 없음) → 통과 `swift test` 종료 코드 0(`PulseTargetAdapterTests` 8개) (`3720d9b`)
- [x] `SwiftUITargetStore`를 id · restingValues만 갖게, `SwiftUITargetRegistry`를 TargetID → Store와 마운트 상태만 알게 다시 써요. `PulseTargetBinding`은 더 쓰지 않아요 — 확인: `swift test` 종료 코드 0(`unmountedTargetIsNotRequired`, `targetIDPulsePlaysOnMountedTarget`, `unmountReleasesSlot`). Store는 id · `isFrameDriving` · 마지막으로 그린 값 · 마운트 수(`mountCount`)만 들어요 (`3720d9b`)
- [x] `View+PulseTarget.swift`의 `PulseTargetModifier`를 `TimelineView(.animation(paused:))` 샘플링으로 다시 써요. Push 중 동작은 Q3 답을 따라요 — 확인: `swift test` 종료 코드 0(`hiddenTargetDrawsTransparentFirstBody`, `playOnAppearDrawsStartValues`), 눈 확인(아래) (`3720d9b`)
- [x] `Pulse+SwiftUI` · `Timeline+SwiftUI`의 `play()`가 `@discardableResult PulsePlayback`을 돌려주게 하고, `PulseTarget.cancel` · `isPlaying`은 슬롯 소유자에게 맡겨요 — 확인: `swift test` 종료 코드 0(`playReturnsPlayback`, `timelinePlayReturnsPlayback`, `targetCancelReleasesOnlyItsSlot`, `PublicDSLCompileTests`) (`3720d9b`)
- [x] `Runtime/` 14개 파일, `PlaybackRuntime.swift`, `MotionPlaybackSession`, `PulsePlayer`, `PulseInitialPresentationBarrier`, `SwiftUIPresentationGate`, `SwiftUIFrameBoundaryProvider`, `TargetMountToken`, `SwiftUIRenderer`를 지워요 — 확인: Sources 22개 파일 2,311줄 삭제(`git show --numstat`), `sh Scripts/check-core-imports.sh && swift build && swift test` 종료 코드 0 (`3720d9b`)
- [x] v3 19절 삭제 목록의 테스트를 지워요. `RuntimeContractTests`는 런타임 테스트 3개만, `PulseTests.swift`는 PulsePlayer 테스트만 지우고, `PulseTargetTests.swift:232` TargetID 재생 테스트는 R8에 맞게 고쳐요 — 확인: 테스트 10개 파일 삭제, `swift test` 종료 코드 0(`targetIDPulseTakesSlot`이 :232 테스트를 대신해요) (`3720d9b`)

### 5. Core 한 표현으로 정리 (R9, R10)

대상: PulseCore/Compiler(`PlaybackPlanCompiler`, `MotionPlan`, `TimelineConflictValidator`, `PulseSchedule`, `TimelineSchedule`, `CompiledPlaybackPlan` 삭제), Description `Pulse.swift`(binding 삭제), PulseCoreTests의 `MotionPlanTests` · `PlaybackPlanCompilerTests` · `TimelineConflictValidatorTests`

건드리지 않을 것: Pulse 모듈, PulseTests(`makeSchedule()`은 D-7대로 그대로 둬요. 공개 범위는 Q12에서 정했어요), Benchmarks, `Scripts/check-core-imports.sh`

완료 조건: `! git grep -q -e CompiledPlaybackPlan -e PulseTargetBinding -- Sources Tests && swift test` 종료 코드 0

- [x] 검사 먼저: 위 grep 조건을 4단계가 끝난 시점에 돌리면 종료 코드 1이에요(`CompiledPlaybackPlan`은 Compiler 5개 파일과 `MotionPlanTests`, `PulseTargetBinding`은 `Pulse.swift`와 `MotionPlanTests:74-86`에서 나와요) — 확인: 실패 `62fb678`에서 `! git grep -q -e CompiledPlaybackPlan -e PulseTargetBinding -- Sources Tests` 종료 코드 1(`CompiledPlaybackPlan.swift`, `MotionPlan.swift`, `PlaybackPlanCompiler.swift`, `PulseSchedule.swift`, `TimelineSchedule.swift`, `Pulse.swift`, `MotionPlanTests.swift`) → 통과 완료 조건 종료 코드 0 (`1eda911`)
- [x] Compiler가 MotionPlan을 직접 출력하게 하고 `MotionPlan.init(_ compiledPlan:)`을 지워요 — 확인: `swift test` 종료 코드 0(`PlaybackPlanCompilerTests` 8개를 `MotionPlan` Segment · `orderedSegments` 기준으로 고침). `Duration` 변환은 `Duration+TimeInterval.swift`로 옮겼어요 (`1eda911`)
- [x] `TimelineConflictValidator` 입력을 Segment로 바꿔요. 비교 횟수 지표는 남겨요 — 확인: `swift test` 종료 코드 0(`validationWorkGrowsLinearly`가 10,000개 Segment에서 검사 10,000회 · 직전 비교 9,999회) (`1eda911`)
- [x] `PulseSchedule` · `TimelineSchedule`을 MotionPlan에서 만들게 해요(D-7). 오류 변환은 그대로예요 — 확인: `swift test` 종료 코드 0(`RuntimeContractTests` Golden 2개 · 오류 계약 2개, `TimelineTests`) (`1eda911`)
- [x] `Pulse.swift`에서 `PulseTargetBinding`, `binding`, package init을 지우고 `MotionPlanTests:74-86` binding 테스트를 지워요(D-5) — 확인: 완료 조건 종료 코드 0. `Pulse`의 `==` · `hash`는 합성된 구현을 써요 (`1eda911`)
- [x] PulseCore에 남은 `package` 선언을 Adapter SPI만 남도록 정리해요(D-4) — 확인: `package` 선언 121개 → 32개(`grep -c` 합계), `sh Scripts/check-core-imports.sh && swift build && swift test` 종료 코드 0. PulseTests가 읽는 테스트용 SPI는 D-13대로 남겼어요(2026-12-04 사용자 확인) (`1eda911`)
- [x] `Pulse.makeSchedule()` · `Timeline.makeSchedule()`을 public으로 되돌려요(Q12) — 확인: 실패 저장소 밖 임시 패키지(`.package(path:)`로 Pulse 의존)의 `swift build` 종료 코드 1("'makeSchedule' is inaccessible due to 'package' protection level") → 통과 종료 코드 0, `sh Scripts/check-core-imports.sh && swift test` 종료 코드 0 (`87ea06d`)

### 6. 데모 정리 (R11)

대상: `Demo/PulseDemo/PulseDemo.xcodeproj/xcshareddata/xcschemes/PulseDemo.xcscheme`, `TimelinePreviewView.swift`, `Demo/PulseDemo/PulseDemo/Spike/`(Q7)

건드리지 않을 것: Sources, Tests, SpikeTools

완료 조건: `! git grep -q -e PULSE_RUNTIME -e SpikeEngine -- Demo` 종료 코드 0, 데모 `xcodebuild … build` 종료 코드 0

눈 확인: Simulator에서 Timeline Preview 제목이 16pt 아래에서 올라오고, Spike 다섯 시나리오 화면이 Pulse API로 재생돼요

눈 확인 결과(2026-12-04, iPhone 16 Pro Max · iOS 18.3 Simulator, Debug, `simctl io recordVideo`): Timeline Preview Push에서 제목이 처음 보인 프레임은 쉬는 위치보다 약 14pt 아래의 흐린 상태였고, 약 12프레임 동안 올라오며 밝아졌어요(시작값 16pt, 3배 해상도 녹화에서 42px 차이). Spike 다섯 시나리오(Push, Zoom 전환, Sheet, Tab 전환, 조건부 삽입) 모두 원점 전 프레임은 `t=armed`로 콘텐츠가 보이지 않았고, 원점 뒤 프레임마다 t가 약 17ms씩 늘며 제목 → 카드 → Stagger 순서로 재생됐어요. 다섯 녹화의 마지막 프레임은 모두 `t=1120`(시간표 길이 1.12초)이고 모든 요소가 보였어요. Push의 Replay는 모든 요소를 시작 상태로 되돌린 뒤 tap+44ms에 t=0으로 다시 재생했어요.

- [x] 검사 먼저: 위 grep 조건이 지금 종료 코드 1이에요 — 확인: 실패 `87ea06d`에서 `! git grep -q -e PULSE_RUNTIME -e SpikeEngine -- Demo` 종료 코드 1(`PulseDemo.xcscheme:55`, `SpikeEngine.swift:2`) → 통과 종료 코드 0 (`62bbd68`)
- [x] scheme에서 `PULSE_RUNTIME`을 지우고 제목 translateY를 8에서 16으로 되돌려요 — 확인: 완료 조건 grep 종료 코드 0, 데모 `xcodebuild … -configuration Debug build`와 `-configuration Release build` 종료 코드 0, 눈 확인(위) (`62bbd68`)
- [x] `SpikeScenarioViews` 다섯 시나리오를 Pulse API로 옮기고 `SpikeEngine` · `SpikeLog`를 지워요(Q7) — 확인: 두 파일 삭제, 데모 Debug · Release 빌드 종료 코드 0, 눈 확인(위) (`62bbd68`)

### 7. 문서 (R12)

대상: `README.md`, `docs/timeline-initial-playback-troubleshooting.md`, 기존 문서 처리(Q9), `Demo/PulseDemo/SpikeTools/README.md`(D-14)

건드리지 않을 것: Sources, Tests, Demo(`SpikeTools/README.md`만 D-14대로 고쳐요)

완료 조건: `! git grep -q -e PulseInitialPresentationBarrier -e PlaybackReadinessBarrier -- docs/timeline-initial-playback-troubleshooting.md && git grep -q PulsePlayback -- README.md` 종료 코드 0

- [x] 검사 먼저: 위 조건이 지금 종료 코드 1이에요(troubleshooting 문서 :85, :87에 Barrier 이름이 있어요) — 확인: 실패 `62bbd68`에서 완료 조건 명령 종료 코드 1(troubleshooting :85 · :87, README에 `PulsePlayback` 0건) → 통과 종료 코드 0 (`7407b63`)
- [x] README에 `play()`의 `PulsePlayback` 반환과 사용 예, `PulsePlayer` 제거를 반영하고 `README.md:291` 문장을 R8에 맞게 고쳐요 — 확인: 완료 조건 종료 코드 0, README의 `PulsePlayback` 사용 예 · `PulseTarget(id:)` · TargetID Pulse `play()`를 저장소 밖 임시 패키지(scratchpad, `.package(path:)`)에 옮겨 `swift build` 종료 코드 0, `! git grep -q "직접 재생할 수는 없습니다" -- README.md` 종료 코드 0 (`7407b63`, `6d29e3d`)
- [x] troubleshooting 문서를 원점 규칙 B 설명으로 다시 써요 — 확인: 완료 조건 종료 코드 0, 문서의 상수(25ms · 2번 · 250ms · 1/30초 · 2ms)를 `Sources/PulseCore/Playback/OriginRule.swift`와 대조 (`7407b63`)
- [x] Q9 답대로 v3 html에 대체 표시를 붙이고 runtime-v2 문서를 archive로 옮겨요 — 확인: `git show --name-status -M --format= 7407b63 | grep -c '^R'` 출력 11 · 종료 코드 0, `head -1 docs/core-v3-tech-spec.html`이 대체됨 주석(눈 확인) (`7407b63`)
- [x] SpikeTools README의 "로그" 절과 이전 문서 링크를 지금 Spike 화면(노란 계측 문자열)과 이 스펙에 맞게 고쳐요(D-14) — 확인: `! git grep -q -e Pulse.Spike -e core-v3-tech-spec -- Demo/PulseDemo/SpikeTools/README.md` 종료 코드 0, 계측 문자열 형식을 `SpikeScenarioViews.swift:276-287`과 대조 (`7407b63`)

### 8. 통합 확인 (R13)

대상: 없음(확인만)

건드리지 않을 것: 모든 코드

완료 조건: `swift build && swift test && sh Scripts/check-core-imports.sh` 종료 코드 0, 데모 Release `xcodebuild` 종료 코드 0

눈 확인: iPhone 15 Pro Max에서 Release로 Push, Zoom, Sheet, Tab, 조건부 삽입을 확인해요. 완성 상태가 깜빡이지 않고, 시작 상태가 1프레임 이상 보이고, 같은 원점의 Target이 같은 프레임에 출발하고, Replay와 첫 진입의 곡선이 같아야 해요. SpikeTools로 녹화해 첫 표시 프레임을 진행 기록에 남겨요

- [x] 전체 명령을 실행해요 — 확인: `swift build && swift test && sh Scripts/check-core-imports.sh` 종료 코드 0(PulseTests 28개 · PulseCoreTests 65개), 데모 `xcodebuild -project Demo/PulseDemo/PulseDemo.xcodeproj -scheme PulseDemo -configuration Release -destination 'platform=iOS Simulator,id=<iPhone 16 Pro Max 기기 id>' CODE_SIGNING_ALLOWED=NO build` 종료 코드 0 (`7407b63`, 2026-12-04)
- [x] 실기기 다섯 시나리오를 눈으로 확인하고 기록해요 — 눈 확인: iPhone 15 Pro Max(iOS 26.3)에 qakit `--build release`로 Release 앱을 설치하고, Mac에서 iPhone 화면 캡처(AVFoundation)로 녹화해 프레임마다 노란 계측 문자열을 읽었어요. 다섯 시나리오 모두 완성 상태가 먼저 보이지 않았고, 카드와 액션 상자가 같은 프레임에 나타났어요. Replay는 armed 2~3프레임 동안 시작 상태를 그렸어요. Push 첫 진입과 Replay의 같은 t(600~883ms) 프레임에서 첫 Stagger 항목 밝기가 같았어요(0 · 22 · 102 · 131 · 151 · 161 · 164). 화면 캡처가 60fps를 넘지 않아 120Hz의 한 프레임 깜빡임은 이 방법으로 볼 수 없어요(확인 못 한 것). 결과는 구현 기록의 "검증(8단계, 실기기)"에 있어요 (`c442b6a`, 2026-12-05)
- [x] 저전력 모드에서 한 시나리오를 확인해요(확인 못 한 것의 "화면 갱신이 30Hz가 되면…" 항목) — 눈 확인: 사용자가 iPhone에서 저전력 모드를 켰다고 알려 준 뒤 Push Replay를 녹화했어요. armed 3프레임 뒤 tap+56에 t=0이고, 프레임 간격은 16~17ms였어요. 캡처의 상태 막대는 9:41 고정 표시라 저전력 표시를 화면으로는 확인하지 못했어요 (`c442b6a`, 2026-12-05)

## 근거 1. 이 저장소 코드 조사 (main fa95f6e, 2026-12-03)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| 기본 런타임 | 인자 `-PulseRuntimeV2`나 `PULSE_RUNTIME=v2`가 없으면 `.legacy` | `Sources/Pulse/Runtime/PlaybackRuntimeMode.swift:53-58` |
| 데모 런타임 | scheme LaunchAction에 `PULSE_RUNTIME=v2` | `PulseDemo.xcscheme:55` |
| 최초 진입 우회 | Barrier가 keyWindow에서 ViewController 트리를 훑어 `transitionCoordinator`를 기다려요. DisplayLink 대기는 `refreshCount: 0`이라 실제로 돌지 않아요 | `PulseInitialPresentationBarrier.swift:14-31`, `:19`, `:92` |
| V2 Gate | 같은 표시 주기에 마운트된 Target을 공유 FrameBoundary 뒤에 Ready로 만들어요 | `SwiftUIPresentationGate.swift:13-16`, `:48-79` |
| 두 런타임 분기 | `play()`가 selector로 `PulsePlayer`와 `PlaybackRuntime.shared.play`로 갈려요 | `Pulse+SwiftUI.swift:50-64`, `Timeline+SwiftUI.swift:55-62` |
| Store 이중 필드 | `activeSession`(Legacy)과 `activeLease`(V2), `presentationState`, `mountTokens`를 한 객체에 들어요 | `SwiftUITargetStore.swift:23-45` |
| P1 연결 코드 | `package struct PulseTargetBinding`(UUID), `Pulse.binding`, ==와 hash에서 제외 | `Pulse.swift:44-62`, `:85-108` |
| 이중 표현 | "기존 Runtime이 사라지는 P5까지 두 표현을 함께 만듭니다", `MotionPlan.init(_ compiledPlan:)` | `MotionPlan.swift:5-7`, `:43-55` |
| 줄 수 | Sources 4,437줄. Pulse/Runtime 1,281, Pulse/SwiftUI 1,831, PulseCore/Compiler 805, Description 436 | `wc -l` |
| 공개 API | `play()`는 Void. `PulsePlayer`, `PulseSchedule`, `TimelineSchedule`이 공개예요 | `Pulse+SwiftUI.swift:43`, `Timeline+SwiftUI.swift:53`, `PulsePlayer.swift:11` |
| Easing 수치 | Bezier ease(0.42,0,0.58,1) · out(0,0,0.58,1) · expo(0.16,1,0.3,1) · back(0.34,1.56,0.64,1). Spring quick 0.25/0, basic 0.50/0, small 0.38/0, medium 0.35/0.12, large 0.55/0.18, slow 1.10/0 | `Easing+SwiftUI.swift:28-63`, `Easing.swift:60-70` |
| 스파이크 상수 | 25ms `:235-236`, 2회 `:331-333`, 250ms `:232-233`, 33.3ms `:238-239`, 2ms `:296` · `:359` | `Demo/PulseDemo/PulseDemo/Spike/SpikeEngine.swift` |
| 철학 문서 약속 | `timeline.play()`가 Handle을 돌려주고 pause · resume · cancel · seek를 약속해요. 지금 코드에는 없어요 | `docs/pulse-motion-system-core-philosophy.md:521-545` |
| 테스트 | PulseCoreTests 33개는 모두 순수 DSL · Compiler. PulseTests 중 10개 파일이 Legacy · V2 런타임 계약 | 각 테스트 파일 `@Test` |
| 검증 명령 | `swift test`, `sh Scripts/check-core-imports.sh`, 데모 `xcodebuild`. `.github/`가 없어 CI는 없어요 | README.md:387, `Scripts/check-core-imports.sh`, `docs/core-runtime-baseline.md:109-117`(모두 `fa95f6e` 기준. 지금은 README.md:424. baseline 문서는 `docs/archive/runtime-v2/`로 옮긴 뒤 머지 후 지웠고 `d9afa61`에 남아 있어요) |
| 미병합 우회 | `codex/feat/#15`에만 `SwiftUIContainerTransitionProvider`(45d61fe), Liquid Glass 진단 데모(2e1d21d)가 있어요 | `git diff --name-status main...origin/codex/feat/#15` |

## 근거 2. 웹 조사 (Apple 공식 문서 · WWDC23 · 포럼, 2026-12-03)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| `TimelineView` date | "스케줄에서 이번 갱신을 일으킨 date"예요. 렌더 · 표시 시각이라는 문구는 없어요 | developer.apple.com/documentation/swiftui/timelineview/context/date |
| `.animation(paused:)` | iOS 15+. `paused`는 "If the schedule should stop generating updates" | developer.apple.com/documentation/swiftui/timelineschedule/animation(minimuminterval:paused:) |
| `TimelineView` 알려진 문제 | 배경 `TimelineView(.animation)`이 같은 화면의 다른 애니메이션을 떨리게 해요. 실기기 iOS 17 · 18, paused면 사라져요. Apple 답 없음 | developer.apple.com/forums/thread/766948 (2024-10) |
| CustomAnimation | iOS 17+. `animate(value:time:context:)`로 자체 곡선을 그려요. 밖에서 progress를 조회하거나 seek하는 API는 없어요 | developer.apple.com/documentation/swiftui/customanimation |
| KeyframeTimeline | iOS 17+. `value(time:)`로 임의 시각 샘플링이 돼요. 도중에 keyframe을 바꾸면 부드럽게 이어지지 않아요 | developer.apple.com/documentation/swiftui/keyframetimeline, WWDC23 10157 |
| Spring | `init(duration:bounce:)` 예시 (0.5, 0.3) = mass 1, stiffness 157.9, damping 17.6. ω₀ = 2π/duration, ζ = 1 − bounce로 검산하면 맞아요. 수식 원문은 문서에 없어요 | developer.apple.com/documentation/swiftui/spring |
| `settlingDuration` | target 1.0, initialVelocity 0, epsilon 0.001로 계산해요. iOS 17 · macOS 14 | developer.apple.com/documentation/swiftui/spring/settlingduration |
| CADisplayLink | `targetTimestamp`는 다음 프레임 표시 시각이에요. 실제 프레임레이트는 저전력 · 열 상태에 따라 떨어질 수 있어요(iOS 15+) | developer.apple.com/documentation/quartzcore/cadisplaylink/targettimestamp |
| macOS | `NSView.displayLink(target:selector:)`는 macOS 14+ | developer.apple.com/documentation/appkit/nsview/displaylink(target:selector:) |
| iOS 26 전환 | `navigationTransition(.zoom)`에서 원본 뷰 사라짐 · 깜빡임 보고(iOS 26.0 · 26.1). onAppear 시점 어긋남을 직접 다룬 공식 언급은 없어요 | developer.apple.com/forums/thread/807208 |

## 근거 3. 이전 방향 문서 (docs/core-v3-tech-spec.html, 8f30bb1 · 2026-10-24)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| 근본 원인 | F1 재생 시작 시각이 모델 밖, F2 시계 두 개, F3 철학 문서와 반대 실행 모델, F4 무거운 소유권 장치, F5 이중 런타임, F6 DSL 값이 실행 객체를 품음 | v3 03절 |
| 우회 정책 이력 | 정책 A(전환 끝 대기 + DisplayLink) 6c8d86c, 10ba1d5 · 데모 값 축소 57f4c7b · 정책 B(다음 프레임) WBS 01~06 · 정책 C(전환 시작) 45d61fe | v3 02절 |
| 스파이크 1차 | Simulator 60Hz. 규칙 A는 Sheet t=136ms 실패 · Zoom 앞부분 손실, 규칙 B는 다섯 시나리오 통과. 조건부 삽입은 약 160ms 대기 | v3 07절 |
| 스파이크 2차 | iPhone 15 Pro Max Release에서 규칙 B를 육안 확인. 반복 측정값과 Instruments 기록은 없어요 | v3 07절 |
| 원점 Fixture | Push 58.8 · Zoom 226.0 · Sheet 275.7 · Tab 84.1 · 조건부 삽입 186.3 · 상한 300 (ms) | v3 18절 |
| 확정 결정 | DSL 선언 문법 유지 · `play()` 반환형만 변경, codex/feat/#15 보관, iOS 17 · macOS 14 유지 | v3 08절(2026-10-25) |

## 근거 4. Spring 정착 시간 실측 (메인 실행, 2026-12-04)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| 명령 | SwiftUI `Spring(duration:bounce:)`의 `value(target: 1.0, initialVelocity: 0, time:)`를 0.1ms 간격으로 3초까지 재서, 끝값과 0.001 넘게 차이 나는 마지막 시각을 찾았어요 | `swiftc -O main.swift && ./probe` (scratchpad 실행) |
| 출력 | `0.35 0.12 settlingDuration 0.6158481566106874 true last-exceed 0.484099999999963` | 실행 출력 |
| 출력 | `0.55 0.18 settlingDuration 0.9870606236816739 true last-exceed 0.7546999999999332` | 실행 출력 |
| 출력 | `0.5 0.0 settlingDuration 0.7999999999999999 true last-exceed 0.7346999999999354` | 실행 출력 |
| 우리 값 | `SpringCurve.settlingTime`은 medium 0.48438949907791784, large 0.796969335056562 | `SpringContractTests` 실패 출력(D-9 전) |

## 근거 5. PulseCore `package` 정리 빌드 결과 (메인 실행, 2026-12-04)

| 항목 | 내용 | 근거 |
| --- | --- | --- |
| 명령 | PulseCore의 `package` 선언을 모두 지운 뒤 `swift build --build-tests`를 돌리고, 오류가 난 선언만 되살렸어요 | 실행 출력 |
| 출력 | `PlaybackDefinitionSnapshot.swift:37:10: error: enum case in a package enum uses an internal type` (`:38:10`도 같아요) | 실행 출력 |
| 출력 | `SpringContractTests.swift:11:21: error: cannot find 'SpringCurve' in scope` | 실행 출력 |
| 출력 | `PulseTargetAdapterTests.swift:112:26: error: 'required' is inaccessible due to 'internal' protection level` (`targets`도 같아요) | 실행 출력 |
| 확인 | `public extension` 안의 `makeSchedule()`은 `package`를 지우면 오류 없이 public이 돼서 `package`로 되돌렸어요(이후 Q12로 public, `87ea06d`) | `git grep -n "func makeSchedule" fa95f6e^ -- Sources`(P1 전에는 public) |

## 진행과 이력

### 구현 기록 (`7225644`, 2026-12-05)

기준: main `fa95f6e` → `feat/core-v3-rebuild` `7225644`. 8단계까지예요(8단계는 확인만 했고, troubleshooting 문서의 저전력 관찰 한 줄을 고쳤어요).

![Pulse Core v3 다시 짓기 구현 (8단계까지)](images/core-v3-rebuild-arch.svg)

```text

문서                   ~ README.md  재생 핸들 PulsePlayback 절 · 사용 예 · 범위 표 · PulsePlayer 없음 안내 · [-TargetID Pulse는 play() 불가 · 값 관찰 설명-]
                       ~ timeline-initial-playback-troubleshooting.md  원점 규칙 B · 구현 위치 · 알려진 한계 · [-PulseInitialPresentationBarrier · PlaybackReadinessBarrier-]
                       ~ core-v3-tech-spec.html  대체됨 주석 · 머리 안내 문단(Q9)
                       - runtime-v2 문서 11개  [-docs/archive/runtime-v2/로 옮긴 뒤(Q9) 머지 후 삭제-]
데모 · 스크립트        ~ check-core-imports.sh  Sources/ 금지 문자열 9개 검사 추가
                       ~ SpikeScenarioViews  다섯 시나리오를 Timeline.play()로 · tap+ / t 계측 문자열 · [-Push · 현재 런타임 비교 · 원점 규칙 A/B 선택-]
                       + SpikeTapClock  탭 시각 · tap+ 기준점 (기존 파일 안)
                       ~ SpikeTools/README.md  화면 위 계측 문자열 절 · 스펙 8단계 링크(D-14) · [-로그 절(Pulse.Spike)-]
                       ~ TimelinePreviewView  제목 translateY 8 → 16
                       ~ PulseDemo.xcscheme  [-PULSE_RUNTIME=v2-]
                       - SpikeEngine · SpikeLog  [-SpikePlan · SpikeSegment · SpikePlayback · SpikeOriginRule-] · [-SpikeEasing · CubicBezier 복제 · SpikeTargetModifier · os 로그-]
                       - PulseRuntimeBaseline  [-Benchmarks/ 실행 타깃 · makeSchedule() 시간 측정-]
테스트                 + EvaluatorTests.swift  Bezier 4토큰 × 101점, Spring 정착, sample 7개
                       + SpringContractTests.swift  SwiftUI Spring 곡선 1ms · 1e-3, 정착(D-9)
                       + OriginRuleTests.swift  Fixture 6개 원점 · required · 2ms 묶기
                       + PulsePlaybackTests.swift  pause · seek · 1/30초 상한 · finished · cancel
                       + PlaybackCoordinatorTests.swift  Replay 슬롯 · 부분 겹침 · Replay 100회 해제
                       + PulseTargetAdapterTests.swift  play() 반환 · .hidden 첫 body · required · TargetID 재생
                       ~ PulseTargetTests · PulseTests · RuntimeContractTests · PublicDSLCompileTests  준비 장벽 · PulsePlayer · 런타임 테스트를 지우고 슬롯 기준으로
                       ~ MotionPlanTests · PlaybackPlanCompilerTests · TimelineConflictValidatorTests  Segment · orderedSegments 기준으로 · [-binding 테스트 · startBatches · motionIndex-]
                       - 런타임 테스트 10개 파일  [-PresentationGateTests 외 9개-]
Pulse SwiftUI Adapter  ~ Pulse+SwiftUI · Timeline+SwiftUI  play() → @discardableResult PulsePlayback · [-legacy / runtimeV2 분기-]
                       ~ PulseTarget  cancel · isPlaying → 슬롯 소유자 · [-waitsForInitialPresentation-]
                       ~ PulseTargetModifier  TimelineView(.animation(paused:)) 샘플링 · [-숨김 레이어 · .task 대기-]
                       ~ SwiftUITargetRegistry  TargetID → 마운트 Store · coordinator · [-PulseTargetBinding 조회-]
                       ~ SwiftUITargetStore  id · isFrameDriving · 마지막 값 · mountCount · [-activeSession · activeLease · mountTokens-]
                       ~ Easing+SwiftUI  제어점 · bounce를 Core에서 읽음 · [-swiftUIBounce-]
                       - PulsePlayer · MotionPlaybackSession  [-Legacy 재생 경로-]
                       - PulseInitialPresentationBarrier  [-keyWindow · transitionCoordinator-]
                       - SwiftUIPresentationGate · FrameBoundaryProvider · TargetMountToken  [-CADisplayLink 경계 대기-]
                       - SwiftUIRenderer  [-경계 쓰기 + withAnimation-]
Pulse Runtime          - Runtime/ 14개 파일 · PlaybackRuntime.swift  [-Scheduler · Session · Lease · Selector-]
PulseCore Playback     + PulsePlayback  armed · running · paused · finished · cancelled · frame · values · release · onStateChange
                       + PlaybackCoordinator  TargetID별 슬롯 하나 · 최신 요청이 이김 · start · owner · release
                       + OriginRule  25ms × 2 · 250ms · 1/30초 · 2ms
                       - Playback/.gitkeep  [-빈 폴더 표시-]
PulseCore Evaluator    + MotionPlan+Sample  sample(_:at:) · sample(at:) · settleDuration · Spring 잔여 진동 이어받기(Q2)
                       + CubicBezier  Newton 8회 + 이분법 1e-6
                       + SpringCurve  ω₀ = 2π/duration, ζ = 1 − bounce · settlingTime(ε 0.001)
PulseCore Compiler     ~ PlaybackPlanCompiler  MotionPlan 직접 출력 · (시작, 선언 순서) 정렬
                       ~ MotionPlan  orderedSegments · isOrdered · [-init(_ compiledPlan:)-]
                       ~ TimelineConflictValidator  (Target, Segment) 입력 · 비교 횟수 지표 유지
                       ~ PulseSchedule · TimelineSchedule  MotionPlan에서 만듦 · 오류 변환 그대로 · makeSchedule() public으로 되돌림(Q12)
                       + Duration+TimeInterval  init(validatedTimeInterval:) · timeInterval
                       ~ MotionValidator · MotionDurationResolver  package → internal (D-4)
                       ~ PlaybackDefinitionSnapshot  case 값 타입은 package · 그 멤버는 internal (D-13)
                       - CompiledPlaybackPlan  [-CompiledMotion · CompiledTargetTrack · PlaybackStartBatch-]
PulseCore Description  ~ Pulse  target · motions만 가진 값 · [-PulseTargetBinding · binding · package init-]
                       ~ Easing  Bezier.controlPoints · Spring.bounce (package)
                       ~ MotionValues  interpolating(_:progress:) · value(of:)
PulseCore Preset       ~ AnimateTransition  motions package → internal (D-4)

흐름: MotionPlan+Sample → MotionPlan(tracks), MotionPlan+Sample → CubicBezier(y(x)), MotionPlan+Sample → SpringCurve(x(t)), MotionPlan+Sample → MotionValues(보간), Easing+SwiftUI → Easing, PulsePlayback → OriginRule(원점 판정), PulsePlayback → MotionPlan+Sample(sample), PlaybackCoordinator → PulsePlayback(release), Pulse+SwiftUI · Timeline+SwiftUI → SwiftUITargetRegistry, SwiftUITargetRegistry → PlaybackCoordinator(start), PulseTargetModifier → SwiftUITargetStore(draw), SwiftUITargetStore → PulsePlayback(values), PulseTargetModifier → SwiftUITargetRegistry(mount), PulseTarget → SwiftUITargetRegistry(cancel), PlaybackPlanCompiler → MotionPlan, PlaybackPlanCompiler → TimelineConflictValidator(충돌 검사), PulseSchedule · TimelineSchedule → PlaybackPlanCompiler(compile), SpikeScenarioViews → Pulse+SwiftUI · Timeline+SwiftUI(play()), SpikeScenarioViews → PulseSchedule · TimelineSchedule(makeSchedule())
```

| 레이어 | 추가 | 변경 | 삭제 |
| --- | --- | --- | --- |
| 문서 | — | `README.md`, `docs/timeline-initial-playback-troubleshooting.md`, `docs/core-v3-tech-spec.html`, 이동: `docs/core-runtime-baseline.md` → `docs/archive/runtime-v2/core-runtime-baseline.md`, `docs/core-runtime-redesign-plan.md` → `docs/archive/runtime-v2/core-runtime-redesign-plan.md`, `docs/core-runtime-wbs/01-contract-and-baseline.md` → `docs/archive/runtime-v2/core-runtime-wbs/01-contract-and-baseline.md`, `docs/core-runtime-wbs/02-playback-plan-compiler.md` → `docs/archive/runtime-v2/core-runtime-wbs/02-playback-plan-compiler.md`, `docs/core-runtime-wbs/03-clock-and-scheduler.md` → `docs/archive/runtime-v2/core-runtime-wbs/03-clock-and-scheduler.md`, `docs/core-runtime-wbs/04-target-binding-and-lease.md` → `docs/archive/runtime-v2/core-runtime-wbs/04-target-binding-and-lease.md`, `docs/core-runtime-wbs/05-presentation-gate.md` → `docs/archive/runtime-v2/core-runtime-wbs/05-presentation-gate.md`, `docs/core-runtime-wbs/06-swiftui-runtime-integration.md` → `docs/archive/runtime-v2/core-runtime-wbs/06-swiftui-runtime-integration.md`, `docs/core-runtime-wbs/07-performance-and-regression.md` → `docs/archive/runtime-v2/core-runtime-wbs/07-performance-and-regression.md`, `docs/core-runtime-wbs/08-legacy-runtime-removal.md` → `docs/archive/runtime-v2/core-runtime-wbs/08-legacy-runtime-removal.md`, `docs/core-runtime-wbs/09-documentation-and-release.md` → `docs/archive/runtime-v2/core-runtime-wbs/09-documentation-and-release.md` | `docs/archive/runtime-v2/core-runtime-baseline.md`(머지 후 삭제), `docs/archive/runtime-v2/core-runtime-redesign-plan.md`(머지 후 삭제), `docs/archive/runtime-v2/core-runtime-wbs/01-contract-and-baseline.md`(머지 후 삭제), `docs/archive/runtime-v2/core-runtime-wbs/02-playback-plan-compiler.md`(머지 후 삭제), `docs/archive/runtime-v2/core-runtime-wbs/03-clock-and-scheduler.md`(머지 후 삭제), `docs/archive/runtime-v2/core-runtime-wbs/04-target-binding-and-lease.md`(머지 후 삭제), `docs/archive/runtime-v2/core-runtime-wbs/05-presentation-gate.md`(머지 후 삭제), `docs/archive/runtime-v2/core-runtime-wbs/06-swiftui-runtime-integration.md`(머지 후 삭제), `docs/archive/runtime-v2/core-runtime-wbs/07-performance-and-regression.md`(머지 후 삭제), `docs/archive/runtime-v2/core-runtime-wbs/08-legacy-runtime-removal.md`(머지 후 삭제), `docs/archive/runtime-v2/core-runtime-wbs/09-documentation-and-release.md`(머지 후 삭제) |
| PulseCore: Playback | `Sources/PulseCore/Playback/OriginRule.swift`, `Sources/PulseCore/Playback/PlaybackCoordinator.swift`, `Sources/PulseCore/Playback/PulsePlayback.swift` | — | `Sources/PulseCore/Playback/.gitkeep` |
| PulseCore: Evaluator | `Sources/PulseCore/Evaluator/CubicBezier.swift`, `Sources/PulseCore/Evaluator/SpringCurve.swift`, `Sources/PulseCore/Evaluator/MotionPlan+Sample.swift` | — | — |
| PulseCore: Compiler | `Sources/PulseCore/Compiler/Duration+TimeInterval.swift` | `Sources/PulseCore/Compiler/PlaybackPlanCompiler.swift`, `Sources/PulseCore/Compiler/MotionPlan.swift`, `Sources/PulseCore/Compiler/TimelineConflictValidator.swift`, `Sources/PulseCore/Compiler/PulseSchedule.swift`, `Sources/PulseCore/Compiler/TimelineSchedule.swift`, `Sources/PulseCore/Compiler/MotionValidator.swift`, `Sources/PulseCore/Compiler/MotionDurationResolver.swift`, `Sources/PulseCore/Compiler/PlaybackDefinitionSnapshot.swift` | `Sources/PulseCore/Compiler/CompiledPlaybackPlan.swift` |
| PulseCore: Description | — | `Sources/PulseCore/Description/Pulse.swift`, `Sources/PulseCore/Description/Easing.swift`, `Sources/PulseCore/Description/Motion.swift` | — |
| PulseCore: Preset | — | `Sources/PulseCore/Preset/AnimateTransition.swift` | — |
| Pulse: SwiftUI Adapter | — | `Sources/Pulse/SwiftUI/Easing+SwiftUI.swift`, `Sources/Pulse/SwiftUI/Pulse+SwiftUI.swift`, `Sources/Pulse/SwiftUI/Timeline+SwiftUI.swift`, `Sources/Pulse/SwiftUI/PulseTarget.swift`, `Sources/Pulse/SwiftUI/View+PulseTarget.swift`, `Sources/Pulse/SwiftUI/SwiftUITargetRegistry.swift`, `Sources/Pulse/SwiftUI/SwiftUITargetStore.swift` | `Sources/Pulse/SwiftUI/MotionPlaybackSession.swift`, `Sources/Pulse/SwiftUI/PulsePlayer.swift`, `Sources/Pulse/SwiftUI/PulseInitialPresentationBarrier.swift`, `Sources/Pulse/SwiftUI/SwiftUIPresentationGate.swift`, `Sources/Pulse/SwiftUI/SwiftUIFrameBoundaryProvider.swift`, `Sources/Pulse/SwiftUI/TargetMountToken.swift`, `Sources/Pulse/SwiftUI/SwiftUIRenderer.swift` |
| Pulse: Runtime | — | — | `Sources/Pulse/Runtime/PlaybackClock.swift`, `Sources/Pulse/Runtime/PlaybackReadiness.swift`, `Sources/Pulse/Runtime/PlaybackRuntimeMode.swift`, `Sources/Pulse/Runtime/PlaybackRuntimeV2.swift`, `Sources/Pulse/Runtime/PlaybackScheduler.swift`, `Sources/Pulse/Runtime/PlaybackSchedulerHandle.swift`, `Sources/Pulse/Runtime/PlaybackSession.swift`, `Sources/Pulse/Runtime/PlaybackSessionID.swift`, `Sources/Pulse/Runtime/PlaybackSessionRegistry.swift`, `Sources/Pulse/Runtime/ResolvedBindings.swift`, `Sources/Pulse/Runtime/SystemPlaybackClock.swift`, `Sources/Pulse/Runtime/TargetBindingResolver.swift`, `Sources/Pulse/Runtime/TargetBindingSnapshot.swift`, `Sources/Pulse/Runtime/TargetLease.swift`, `Sources/Pulse/PlaybackRuntime.swift` |
| 데모 · 스크립트 | — | `Scripts/check-core-imports.sh`, `Demo/PulseDemo/PulseDemo.xcodeproj/xcshareddata/xcschemes/PulseDemo.xcscheme`, `Demo/PulseDemo/PulseDemo/Spike/SpikeScenarioViews.swift`, `Demo/PulseDemo/PulseDemo/View/TimelinePreviewView.swift`, `Demo/PulseDemo/SpikeTools/README.md`, `Package.swift` | `Demo/PulseDemo/PulseDemo/Spike/SpikeEngine.swift`, `Demo/PulseDemo/PulseDemo/Spike/SpikeLog.swift`, `Benchmarks/PulseRuntimeBaseline/main.swift` |
| 테스트 | `Tests/PulseCoreTests/EvaluatorTests.swift`, `Tests/PulseCoreTests/OriginRuleTests.swift`, `Tests/PulseCoreTests/PlaybackCoordinatorTests.swift`, `Tests/PulseCoreTests/PulsePlaybackTests.swift`, `Tests/PulseTests/SpringContractTests.swift`, `Tests/PulseTests/PulseTargetAdapterTests.swift` | `Tests/PulseCoreTests/MotionPlanTests.swift`, `Tests/PulseCoreTests/PlaybackPlanCompilerTests.swift`, `Tests/PulseCoreTests/TimelineConflictValidatorTests.swift`, `Tests/PulseTests/PulseTargetTests.swift`, `Tests/PulseTests/PulseTests.swift`, `Tests/PulseTests/RuntimeContractTests.swift`, `Tests/PulseTests/PublicDSLCompileTests.swift` | `Tests/PulseTests/PresentationGateTests.swift`, `Tests/PulseTests/TestFrameBoundaryProvider.swift`, `Tests/PulseTests/RuntimeBaselineTests.swift`, `Tests/PulseTests/RuntimeV2IntegrationTests.swift`, `Tests/PulseTests/PlaybackSessionRegistryTests.swift`, `Tests/PulseTests/PlaybackSchedulerTests.swift`, `Tests/PulseTests/TestPlaybackClock.swift`, `Tests/PulseTests/TargetBindingResolverTests.swift`, `Tests/PulseTests/SwiftUIRendererTests.swift`, `Tests/PulseTests/TimelinePlaybackTests.swift` |

계획 밖 변경:

| 파일 | 이유 | 결정 번호 |
| --- | --- | --- |
| `Sources/PulseCore/Playback/.gitkeep` | 빈 폴더를 git에 남기던 파일이에요. 2단계에서 폴더에 소스가 생겨 지웠어요 | — |
| `Sources/PulseCore/Compiler/Duration+TimeInterval.swift` | 지운 `CompiledPlaybackPlan.swift`에 있던 `Duration` 변환을 옮겼어요(5단계) | D-7 |
| `Sources/PulseCore/Compiler/MotionValidator.swift`, `Sources/PulseCore/Compiler/MotionDurationResolver.swift`, `Sources/PulseCore/Compiler/PlaybackDefinitionSnapshot.swift`, `Sources/PulseCore/Preset/AnimateTransition.swift` | 구현 설계 표에 "그대로 씀"이거나 없던 파일이에요. 접근 수준만 바꿨어요(5단계 `package` 정리) | D-4, D-13 |
| `Benchmarks/PulseRuntimeBaseline/main.swift`, `Package.swift`, `docs/archive/runtime-v2/` 11개 | 머지 뒤 사용자 요청으로 Legacy Runtime Baseline 벤치마크 · 실행 타깃 `PulseRuntimeBaseline`과 runtime-v2 아카이브 문서를 지웠어요. 벤치마크는 구현 설계 표에서 "그대로 씀"이었어요 | — |

- 바꾸지 않고 쓴 타입: `MotionPlan.Segment`(start · length · motion · declarationIndex), `MotionValidator` · `MotionDurationResolver`의 검증 · 길이 계산(접근 수준만 바꿨어요)
- 연동한 것: SwiftUI `TimelineView(.animation(paused:))`(Target마다 하나, `SwiftUITargetStore.isFrameDriving`이 paused를 정해요), SwiftUI `Spring(duration:bounce:)`(테스트에서만 대조). PulseCore는 SwiftUI · Observation을 import하지 않아요. `PlaybackCoordinator` 공용 인스턴스는 `SwiftUITargetRegistry.shared.coordinator`예요
- 검증(4단계): `sh Scripts/check-core-imports.sh && swift build && swift test` 종료 코드 0(PulseTests 28개 · PulseCoreTests 66개). 데모 `xcodebuild -project Demo/PulseDemo/PulseDemo.xcodeproj -scheme PulseDemo -configuration Debug -destination 'platform=iOS Simulator,id=<iPhone 16 Pro Max 기기 id>' CODE_SIGNING_ALLOWED=NO build` 종료 코드 0, 같은 명령의 `-configuration Release` 종료 코드 0. 이 기기의 iPhone 16 Pro Max Simulator는 iOS 18.3뿐이라 `OS=26.0` 대신 기기 id로 지정했어요
- 검증(5단계): `! git grep -q -e CompiledPlaybackPlan -e PulseTargetBinding -- Sources Tests && swift test` 종료 코드 0(PulseTests 28개 · PulseCoreTests 65개), `sh Scripts/check-core-imports.sh` 종료 코드 0, `swift build`(Benchmarks 포함) 종료 코드 0. 5단계는 Pulse 모듈과 데모를 고치지 않아 데모 빌드는 다시 돌리지 않았어요
- 검증(Q12): 저장소 밖 임시 패키지(scratchpad, `.package(path:)`로 Pulse를 의존)에서 `pulse.makeSchedule()` · `timeline.makeSchedule()`을 부르면 `87ea06d` 전에는 `swift build` 종료 코드 1("'makeSchedule' is inaccessible due to 'package' protection level"), 뒤에는 종료 코드 0이고 실행 결과 `0.2 0.5`예요. 같은 패키지 안의 테스트는 `package`도 볼 수 있어 PublicDSLCompileTests로는 확인할 수 없었어요. `sh Scripts/check-core-imports.sh && swift test` 종료 코드 0(PulseTests 28개 · PulseCoreTests 65개)
- 검증(6단계): `! git grep -q -e PULSE_RUNTIME -e SpikeEngine -- Demo` 종료 코드 0, 데모 `xcodebuild -project Demo/PulseDemo/PulseDemo.xcodeproj -scheme PulseDemo -configuration Debug -destination 'platform=iOS Simulator,id=<iPhone 16 Pro Max 기기 id>' CODE_SIGNING_ALLOWED=NO build` 종료 코드 0, 같은 명령의 `-configuration Release` 종료 코드 0
- 검증(7단계): `! git grep -q -e PulseInitialPresentationBarrier -e PlaybackReadinessBarrier -- docs/timeline-initial-playback-troubleshooting.md && git grep -q PulsePlayback -- README.md` 종료 코드 0(`62bbd68`에서는 종료 코드 1), `! git grep -q -e Pulse.Spike -e core-v3-tech-spec -- Demo/PulseDemo/SpikeTools/README.md` 종료 코드 0, README 사용 예를 옮긴 저장소 밖 임시 패키지 `swift build` 종료 코드 0. 7단계는 Sources · Tests · 데모 코드를 고치지 않아 `swift test`와 데모 빌드는 다시 돌리지 않았어요
- 검증(8단계, Simulator): 실기기 대신 iPhone 16 Pro Max Simulator(iOS 18.3, 60Hz)에 Release 빌드를 설치해 다섯 시나리오를 `simctl io recordVideo`로 녹화하고 프레임마다 노란 계측 문자열(`tap+` · `t`)을 읽었어요(2026-12-05, `e0637d5`). 다섯 시나리오 모두 화면 전환 중 완성 상태가 먼저 보이지 않았고, 카드와 액션 상자는 같은 프레임에 나타났어요(t=200 직후). 원점(t=0)까지 걸린 시간: Push 약 123ms, Zoom 약 125ms, Sheet 약 211ms, Tab 약 79ms, 조건부 삽입 43ms(armed 3프레임). Replay는 Push 49ms · Zoom 44ms · Sheet 46ms이고 셋 다 armed가 3프레임 보였어요. 원점 뒤 `t`는 `tap+`와 같은 간격(16~17ms)으로 늘었고, 둘이 같이 크게 뛴 구간(예: Push Replay `tap+` 232 → 382 → 615)은 녹화가 프레임을 놓친 것이에요(SpikeTools README의 34ms 규칙). 계측 문자열은 Target과 따로 그리는 `TimelineView`라, t=0으로 표시된 프레임에 제목이 이미 조금 보이는 경우가 있었어요(문자열이 Target보다 한 프레임쯤 늦어요). 120Hz · 실제 표시 시각 · 저전력 모드는 Simulator로 확인할 수 없어 실기기 항목으로 남겨요
- 검증(8단계, 실기기): iPhone 15 Pro Max(iOS 26.3, USB)에 qakit `--build release`로 설치한 Release 앱을 qakit 탭으로 진행하고, Mac에서 iPhone 화면 캡처(AVFoundation `AVCaptureMovieFileOutput`, 약 45~58fps)로 녹화했어요(2026-12-05, `c442b6a`). 원점(t=0)까지 걸린 시간: Zoom 약 90ms, Sheet 약 115~118ms, Tab 약 61ms, 조건부 삽입 65ms(armed 2프레임). Replay는 Push 51ms · Zoom 약 53ms · Sheet 53ms이고 armed가 2~3프레임 보였어요. 원점 뒤 `t`는 `tap+`와 같은 간격으로 늘었어요. Push 첫 진입은 계측 문자열이 전환이 끝날 때까지(약 tap+556) iOS 26 내비게이션 바 아래에 가려 원점 시각을 읽지 못했어요. 같은 프레임들에서 제목은 전환 중 흐린 상태에서 나타났고 카드 · 액션 상자는 숨은 상태로 시작했어요. Push 첫 진입과 Replay의 곡선은 같은 t의 프레임에서 첫 Stagger 항목 아이콘 영역(110 × 110px)의 평균 밝기를 비교해 확인했어요. t = 600 · 700 · 767 · 800 · 833 · 867 · 883ms에서 두 값이 모두 같았어요(0 · 22 · 102 · 131 · 151 · 161 · 164). 4단계에서 남긴 "첫 녹화 프레임 앞에 시작값 프레임이 있었는지"는 Replay에서 답했어요. armed 2~3프레임 동안 Target이 시작 상태(숨김)로 그려진 뒤 t가 0에서 출발했어요. 첫 진입은 전환과 겹쳐 같은 판단을 할 수 없었어요. 저전력 모드(사용자가 켬)에서 Push Replay는 armed 3프레임 뒤 tap+56에 t=0이었어요. 화면 캡처는 60fps를 넘지 않아 120Hz 동작은 이 방법으로 볼 수 없어요. 확인 중 다른 앱 알림 배너가 화면 위쪽을 덮은 동안에는 Replay · Insert 탭이 배너에 막혀, 배너가 사라진 뒤 다시 녹화했어요. 화면 캡처를 시작하면 USB 연결이 바뀌어 qakit 실행기가 한 번 끊기고 다시 붙어요
- 안과 달라진 점: `MotionValues.value(of:)`를 더했어요(1단계에 package로 더했고, 5단계에서 internal로 바꿨어요. Spring 이어받기용). `SpringContractTests`의 정착 시간 조건은 D-9로 바꿨어요. `PulsePlayback`은 `onStateChange` 콜백으로 상태 변화를 알려요(D-10). `OriginRule`은 package예요(공개 조정 손잡이는 Q10 별도 스펙에서 정해요). `PlaybackCoordinator`에 테스트 확인용 `playbackCount`(슬롯을 가진 재생 수, 5단계부터 internal)를 더했고, `start`는 `rule:`을 받아요(기본값 `OriginRule()`). 공용 인스턴스는 `SwiftUITargetRegistry`가 들어요(4단계). 4단계 Adapter의 동작: 컴파일할 수 없는 선언은 `assertionFailure` 뒤 이미 cancelled인 `PulsePlayback`을 돌려줘요. `PulseTarget.values` 비관찰, `cancel()`은 그 Target만, `isPlaying`은 armed · running, 마운트 없는 `play()`는 armed 유지예요(D-11). `PulseTargetTests`는 단계에 적은 준비 장벽 테스트 3개와 :232 말고도, 프레임 없이 시간이 흐르던 런타임에 기대던 재생 테스트 2개를 슬롯 기준으로 고치고 "생명주기가 끝난 Target" 테스트 1개를 지웠어요(새 Adapter는 화면 프레임이 있어야 시간이 흘러요). 그 Target ID로 마운트된 View가 모두 사라지면(`onDisappear`) 슬롯을 비워요. 상태 변화 반영은 `Task { @MainActor in }`로 다음 런루프에 해요. 5단계: `MotionPlan`에 `orderedSegments` · `isOrdered(_:before:)`(internal)를 더해 Compiler 정렬 · `TimelineSchedule` 투영 · 테스트가 같은 순서 규칙을 써요. `MotionPlanTests`의 기존 실행 계획 비교 테스트는 `orderedSegments` 순서 테스트로 바꿨어요(PulseCoreTests 66 → 65개는 binding 테스트 삭제분이에요). `package` 정리는 D-4 항목이라 5단계 `대상:`에 적지 않은 파일의 접근 수준도 바꿨어요(동작 변경 없음): Compiler의 `MotionValidator` · `MotionDurationResolver` · `PlaybackDefinitionSnapshot`, Evaluator · Playback · Description · Preset 파일. 테스트용 SPI는 D-13대로 남겼어요(2026-12-04 사용자 확인). Q12 답에 따라 6단계 전에 `PulseSchedule.swift` · `TimelineSchedule.swift`의 `makeSchedule()`을 public으로 되돌렸어요(`87ea06d`). 6단계: Spike 화면의 노란 계측 문자열(`tap+… t=…`)은 SpikeTools README의 녹화 분석이 읽으므로 남겼어요. t는 공개 API만으로 `progress × makeSchedule().totalDuration`을 계산하고, 문자열을 그리는 `TimelineView(.animation)`은 Spike 화면이 떠 있는 동안 멈추지 않아요(`PulsePlayback`은 관찰할 수 없어요, D-10). 원점 규칙 A/B 선택과 "Push · 현재 런타임" 비교 화면은 런타임이 하나뿐이라 지웠어요. `SpikeLog`를 지워서 SpikeTools README의 "로그" 절(`Pulse.Spike` 로그)은 더 맞지 않아요. SpikeTools README는 Q13 답(D-14)에 따라 7단계에서 고쳤어요. 7단계: README는 TargetID로 만든 Pulse도 같은 ID의 View가 마운트돼 있으면 `play()`로 재생한다고 적었어요(R8). 이전 README의 "TargetID Pulse는 직접 재생할 수 없다" 문장 2곳을 바꿨어요. runtime-v2 문서는 `git mv`로 옮겨 내용은 그대로이고, wbs 05 · 09의 troubleshooting 상대 링크만 새 위치에 맞췄어요. 검증 명령 줄의 `README.md` · baseline 문서 근거 위치를 지금 위치로 고쳤어요. 검토 뒤 README와 troubleshooting에서 아직 확인하지 않은 프레임 동작을 사실처럼 쓴 문장 4곳을 고쳤어요(`6d29e3d`): Target마다 2ms 안쪽의 다른 시각을 받는다는 문장, macOS에서 같게 동작한다는 문장, 진입 애니메이션의 앞부분을 건너뛰지 않는다는 문장, Timeline 직접 재생에 `PulseTarget`만 쓴다는 문장이에요

### 진행 기록

- 2026-12-03: PR #24(Core v3 P1)를 머지 전 검증했어요(`swift build` 성공, `swift test` 119개 통과, `check-core-imports.sh` 종료 코드 0). squash 머지로 main `fa95f6e`가 됐고 이슈 #18이 닫혔어요.
- 2026-12-03: 조사는 이 저장소(gp-research-code · sonnet)와 웹(gp-research-web · sonnet)으로 했어요. 다른 앱 조사는 띄우지 않았어요(다른 앱 기준 없음, 찾아본 말: 다른 플랫폼 저장소, "~처럼"). 계획은 gp-plan(opus)이 통합했어요.
- 2026-12-03: 검토: 어긋남 13건 중 13건 반영(판정: 어긋남 13 · 애매 10 · 대조 못 함 2). 애매 10건 중 7건 반영(4단계 대상에서 `Easing+SwiftUI` 제외, 단일 프레임 공급원 실험과 전환 뒤 옵션을 "정하지 않은 것"으로, cadence 항목 추가, R7에 관찰 값 미루기 추가, 삭제 줄 수를 2,311줄로, ProfileAction 행 삭제, slug 확정). 순차 단계 의존과 WAAPI 항목, 지시문 항목은 그대로 뒀어요.
- 2026-12-03: 사용자 답 Q1 · Q4 · Q6을 추천대로 받아 D-3 · D-5 · D-7로 정했어요.
- 2026-12-03: 사용자가 "네, 1단계부터 구현해줘"로 승인했어요. 남은 질문 8개는 추천을 채택했어요.
- 2026-12-04: 로컬 브랜치 `feat/core-v3-rebuild`를 만들고 기획 스펙(`6ef26df`)과 1단계 구현(`7cd53e8`)을 커밋했어요(사용자 선택: 브랜치만 만들고 커밋, push · 이슈 없음).
- 2026-12-04: 1단계 완료. SwiftUI `settlingDuration` ±10% 조건이 medium · large에서 실패해 사용자에게 묻고 D-9(실제 곡선 기준)로 바꿨어요.
- 2026-12-04: 2단계 완료(`2e9c5bb`). Fixture 시각은 µs 정수로 적었어요. Push(42.1 − 17.1)와 조건부 삽입(119.7 − 94.7)의 간격이 정확히 25ms라 경계 판정이 부동소수 표현에 기대지 않게 하려는 거예요(`python3`로 ms · 초 Double 뺄셈도 25ms 이하로 나오는 것을 확인했어요).
- 2026-12-04: 3단계 완료(`c6dfdb4`). 새 재생이 슬롯을 가져가면 이전 재생의 `release(_:)`를 불러 그 Target만 놓게 했어요. `PulsePlayback.swift`는 고치지 않았어요. 구현 그림은 왼쪽 화살표 라벨이 겹쳐서 테스트 → 코드 화살표 3개와 `Easing+SwiftUI → Easing` 라벨을 뺐어요.
- 2026-12-04: 4단계 완료(`3720d9b`). Sources 22개 파일(2,311줄)과 런타임 테스트 10개 파일을 지웠어요. `PulseTargetTests` 13개 중 준비 장벽 테스트는 3개였어요. `@Test` 수와 `swift test` 실행 수가 94개로 같아져서 "`@Test` 127개와 실행 결과 119개의 차이" 행을 지웠어요. gp-review(opus) 검토: 어긋남 4 · 애매 9 · 대조 못 함 6. 어긋남 4건(테스트 수 9 → 8, 금지 문자열 20줄 · 8개 파일, Store의 `mountCount`, 검증 명령 destination)과 애매 7건(D-11 · D-12 추가, 그림 화살표 2개, 계획 밖 표 행을 안과 달라진 점으로, 낡은 확인 못 한 것 행, 눈 확인 한계, Fixture 주석 `3552019`)을 반영했어요. 완료 조건의 데모 빌드 근거가 검증 줄에만 있는 점과 `hiddenTargetDrawsTransparentFirstBody`가 Store 값으로 간접 확인한다는 점은 그대로 뒀어요. `Motion+SwiftUI`의 공개 멤버는 `Motion.swiftUIAnimation`, `MotionValues+SwiftUI`는 `View.motionValues(_:)` 하나예요. Simulator 눈 확인은 임시 qa-kit 작업공간(scratchpad, 저장소 밖)의 터치 입력과 `simctl io recordVideo`로 했어요.
- 2026-12-04: 5단계 완료(`1eda911`). Compiler가 `MotionPlan`을 직접 출력하고 `CompiledPlaybackPlan.swift`를 지웠어요. `package`를 모두 지운 뒤 `swift build --build-tests` 오류를 따라 필요한 선언만 되살렸어요. 이때 `public extension` 안의 `makeSchedule()`은 `package`를 지우면 public이 되는 것을 확인해 `package`로 되돌렸어요(공개 API는 그대로예요). PulseTests가 읽는 테스트용 SPI는 남기고 D-13으로 적었어요. gp-review(opus) 검토: 어긋남 5 · 애매 3 · 대조 못 함 3. 어긋남 5건(`frame` · `release` 접근 수준, 그림의 `PlaybackDefinitionSnapshot`, 안과 달라진 점의 접근 수준, `makeSchedule()`을 D-13에서 빼고 Q12로, 우회 표의 "Adapter SPI만")과 애매 3건(D-13을 사용자 확인 대기로, 계획 밖 변경 표 2행, 근거 5)을 반영했어요.
- 2026-12-04: 사용자가 "네, 추천대로 하고 다음 단계 진행해줘"로 Q12(public으로 되돌리기)와 D-13을 정했어요. Q12는 `87ea06d`로 반영했어요.
- 2026-12-04: 6단계 완료(`62bbd68`). Simulator 눈 확인은 임시 qa-kit 작업공간(scratchpad, 저장소 밖)의 탭 입력과 `simctl io recordVideo`로 했어요. 녹화 프레임은 ffmpeg로 잘라 보고, 제목 위치는 3배 해상도 크롭을 비교해 쟀어요. gp-review(opus) 검토: 어긋남 3 · 애매 5 · 대조 못 함 4. 어긋남 3건(`SpikeTapClock` 추가 상자, SpikeTools README 후속 일을 Q13으로, 5단계에 Q12 항목 추가)과 애매 4건(근거 5 확인 행, 삭제 상자 타입 목록, 확인 못 한 것의 확인 방법 2곳, `makeSchedule()` 화살표)을 반영했고, 범위 밖 지적인 ④ 카드의 "Q3 답 전"도 고쳤어요.
- 2026-12-04: 사용자가 "네, 추천대로 하고 다음 단계 진행해줘"로 Q13(SpikeTools README를 7단계에)을 정해 D-14로 적었어요.
- 2026-12-04: 7단계 완료(`7407b63`). 구현과 스펙을 나눠 커밋했어요. gp-review(opus) 검토: 어긋남 1 · 애매 5 · 대조 못 함 2. 어긋남 1건(텍스트 그림 범례 줄)과 애매 5건(확인 못 한 일을 사실처럼 쓴 문서 문장 3곳과 `README.md:357`, `README.md:291` 문장 삭제의 직접 근거, 근거 1의 `README.md:387` 위치, 진행 기록 빈 줄)을 반영했어요(`6d29e3d`). 대조 못 함 2건은 7단계에서 다시 돌리지 않은 `swift test` 개수와 임시 패키지 산출물이에요.
- 2026-12-04: 사용자가 "네, 1단계부터 구현해줘"라고 다시 요청했어요. 1~7단계는 이미 커밋돼 있어 전체 명령으로 다시 확인하고 8단계 첫 항목을 끝냈어요. 실기기(iPhone 15 Pro Max)는 `xcrun devicectl list devices`에서 unavailable이라 남은 두 항목은 기기 연결 뒤에 해요.
- 2026-12-05: 사용자가 "시뮬레이터로안되니"라고 물었고, 시뮬레이터로 먼저 확인하고 실기기 항목은 남겨 두기(추천)를 골랐어요. `완료 조건:`과 눈 확인 조건은 바꾸지 않았어요. qa-kit 임시 작업공간(scratchpad)에서 `qakit --build release`로 Release 앱을 띄워 탭했어요.
- 2026-12-05: 사용자가 iPhone을 연결했고("아이폰연결했어 해봐"), 직접 탭해 달라는 부탁에 "너가해"라고 답해 qakit으로 진행했어요. 저전력 모드는 사용자가 켰어요("켰어, 진행해"). 녹화 파일에는 다른 앱 알림이 찍혀 저장소 밖 scratchpad에만 두고 스펙 · 게시물에 옮기지 않았어요.
- 2026-12-05: 8단계 뒤 PR 전 gp-review(opus) 검토: 어긋남 3 · 애매 6 · 대조 못 함 5. 어긋남 3건(확인 못 한 것의 8단계 확인 방법 3행, 첫 진입 · Replay 곡선 비교, 구현 기록 제목)과 애매 5건(120Hz 한계 행 추가, iOS 26.0 · 26.1 zoom 행으로 좁혀 되살림, 30Hz 항목 이름, 4단계에서 넘긴 시작값 프레임 질문, 개념 정리의 µs 문장)을 반영했어요. 8단계 첫 항목의 근거 커밋(`7407b63`, 실행할 때의 HEAD)은 그대로 뒀어요. troubleshooting 문서의 저전력 한 줄을 관찰에 맞게 고쳤어요(`7225644`). `OriginRule.swift:22` 주석의 µs 문장은 코드라 이번에 고치지 않았어요.
- 2026-12-05: 머지(`d9afa61`) 뒤 사용자가 "이제 레거시 코드들 레거시예제는 지워줘"라고 요청해 `Benchmarks/PulseRuntimeBaseline`(WBS-01 Legacy Runtime Baseline 벤치마크)과 `Package.swift`의 실행 타깃을 지웠어요. 이어서 "아카이브 문서도 지우고 브랜치 만들어서 커밋해줘"라는 요청으로 `docs/archive/runtime-v2/` 11개도 지웠어요. 이 스펙이 근거로 인용한 줄은 `d9afa61`에서 볼 수 있어요. `docs/core-v3-tech-spec.html`은 근거 3이 인용해 남겼어요. README에는 패키지 구성 한 문단, `check-core-imports.sh` 실행법, 관련 문서 절을 더했어요. D-7의 "Benchmarks가 그대로 돌아요"는 결정 당시 이유라 그대로 뒀어요. 데모 화면은 모두 지금 공개 API로 재생해 남겼어요. `swift build` · `swift test`(28 + 65개) · `sh Scripts/check-core-imports.sh` · 데모 `xcodebuild` Release 종료 코드 0이에요.

### 버전 히스토리

| 날짜 | 내용 |
| --- | --- |
| 2026-12-03 | 처음 작성. v3 방향은 유지하고 진행 방식을 "순수 Core → 한 번에 교체 → 정리"로 다시 짠 8단계 체크리스트 |
| 2026-12-03 | 구현 승인. 남은 질문 8개의 추천 채택을 질문 · 결정 · 범위에 반영 |
| 2026-12-04 | 1단계(Evaluator) 완료 반영. R2 정착 조건을 D-9로 바꾸고, 확인한 Spring 항목 2개를 확인 못 한 것에서 지움. 구현 기록 추가 |
| 2026-12-04 | 2단계(Playback · 원점 규칙) 완료 반영. D-10 추가, API 표에 `release` · `onStateChange` 추가 |
| 2026-12-04 | 3단계(PlaybackCoordinator) 완료 반영. 구현 기록 그림 · 파일 표에 Coordinator 추가 |
| 2026-12-04 | 4단계(SwiftUI Adapter 교체 · 기존 런타임 삭제) 완료 반영. 확인 못 한 것 4건 해소, 구현 기록에 삭제 상자 추가, D-11 · D-12 추가 |
| 2026-12-04 | 5단계(Core 한 표현 정리) 완료 반영. 구현 기록에 Compiler · Preset 레이어와 `CompiledPlaybackPlan` 삭제 상자 추가, D-13 · Q12 · 근거 5 추가, 모듈 경계 설명을 남은 SPI 기준으로 고침 |
| 2026-12-04 | Q12 답(public으로 되돌림) · D-13 사용자 확인 반영. 6단계(데모 정리) 완료 반영, 구현 기록에 데모 상자 추가 |
| 2026-12-04 | Q13 답 · D-14 반영. 7단계(문서) 완료 반영, 구현 기록에 문서 레이어 추가 |
| 2026-12-04 | 7단계 검토 반영(`6d29e3d`). 8단계 전체 명령 항목 완료 |
| 2026-12-05 | 8단계 Simulator Release 눈 확인 기록. 실기기 · 저전력 항목은 미완료로 둠 |
| 2026-12-05 | 8단계 실기기 · 저전력 확인 완료(8/8). 확인 못 한 것에서 iOS 26 zoom 행을 지우고 30Hz 행을 재현 못 한 상태로 고침 |
| 2026-12-05 | PR 전 검토 반영. 확인 못 한 것 정리(120Hz 행 추가, zoom 행을 26.0 · 26.1로 좁힘), 첫 진입 · Replay 곡선 비교 기록 |
| 2026-12-05 | 머지 뒤 Legacy Runtime Baseline 벤치마크와 runtime-v2 아카이브 문서 삭제 기록. 구현 그림에 삭제 상자 반영 |
