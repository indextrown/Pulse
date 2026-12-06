# CHANGELOG

Pulse의 버전별 변경 내용이에요. 버전은 [Semantic Versioning](https://semver.org/lang/ko/)을 따르고, 1.0 전에는 마이너 버전에서 공개 API가 바뀔 수 있어요.

## 0.5.0 - 2026-12-06

Motion 없이 `Haptic`만 담은 재생에서 진동이 울리지 않던 문제를 고쳤어요.

### 고침

- `.pulse(trigger:) { Haptic.success }`, `Pulse(target:) { Haptic.success }.play()`처럼 `Haptic`만 담은 재생이 진동을 울리지 않고 끝나지도 않았어요. 이제 재생이 시작될 때 한 번 울리고 바로 끝나요.
- Timeline 안에 둔 `Haptic`만 있는 Pulse는 그 Pulse가 시작하는 시각에 울려요. `serial`의 두 번째에 두면 앞 Pulse가 끝날 때 울려요.
- `playCount: .infinite`를 걸어도 반복할 길이가 없으면 한 번 울리고 끝나요.

### 변경

- `Haptic`만 있는 재생은 Target의 모습을 바꾸지 않아요. 숨긴 Target은 숨긴 채로, 앞 재생이 남긴 값은 그대로 둬요.
- 같은 Target에서 다른 재생이 돌고 있으면 `Haptic`만 있는 재생도 다른 재생처럼 그 재생을 대신해요(`interruption` 기본값 `.replace`).

### 0.4.0에서 옮기기

| 0.4.0에서 피해 간 방법 | 0.5.0 |
| --- | --- |
| `Haptic` 옆에 보이지 않는 Motion(`Motion(.opacity(from: 1, to: 1), easing: .bezier(.out), duration: 0.01)`)을 함께 넣기 | `Haptic`만 써요 |

## 0.4.0 - 2026-12-06

`Timeline { }`과 `Pulse { }` 안에서 `if` · `for` · `switch`를 쓸 수 있어요. 재생이 끝났는지 보는 계산과 Spring 곡선 준비를 재생 준비 때 한 번만 해서, Target이 많을 때 프레임마다 드는 비용을 줄였어요. 0.3.0에서 deprecated로 둔 완료 처리 문법은 지웠어요.

### 추가

- **빌더 안 제어문**: `Timeline { }` · `serial` · `parallel` · `stagger(interval:)`와 Motion을 모으는 `{ }` 블록(`Pulse { }`, `.pulse(trigger:) { }`, `.pulseOnAppear { }`, `target.play { }`, `.transition(.pulse { })`) 안에서 `if`, `if`-`else`, `switch`, `for`, `if #available`을 써요.

  ```swift
  Timeline {
      stagger(interval: 0.05) {
          for rowTarget in rowTargets {
              Pulse(target: rowTarget) { AnimateTransition.slide }
          }
      }
      if showsBadge {
          Pulse(target: badgeTarget) { AnimateEffect.pop }
      }
  }
  .play()
  ```

- 조건이 거짓인 `if`는 그 줄을 쓰지 않은 것과 같아요. `stagger` 안에서는 간격 자리도 차지하지 않아요.

### 변경

- 재생 중 프레임마다 모든 Motion 구간을 다시 훑어 정착 시각을 구하던 계산을, 재생을 준비할 때 한 번만 해요. 맥(M1)에서 Target 50개를 `stagger`로 재생할 때 이 계산이 프레임당 약 4.9ms(`spring.basic`)에서 0.001ms 아래로 줄었어요.
- Spring 곡선을 값을 구할 때마다 새로 만들지 않고 재생 준비 때 한 번 만들어요. 반동 없는 Spring(`quick` · `basic` · `small` · `slow`)의 값 계산 비용이 반동 있는 Spring과 비슷해졌어요.
- 공개 API와 그려지는 값, 재생이 끝나는 시각은 그대로예요.

### 삭제

0.3.0에서 deprecated였던 문법이에요.

| 지운 문법 | 대신 쓸 문법 |
| --- | --- |
| `pulse.play(completion: { state in ... })` | `pulse.play().onCompletion { state in ... }` |
| `timeline.play(completion: { state in ... })` | `timeline.play().onCompletion { state in ... }` |

`target.play { ... }`(Motion 블록을 받는 재생)는 다른 API라 그대로예요.

### 0.3.0에서 옮기기

| 0.3.0 | 0.4.0 |
| --- | --- |
| `Timeline(nodes: [.stagger(interval: 0.05, rows.map { .pulse(...) })])` | `Timeline { stagger(interval: 0.05) { for row in rows { Pulse(...) } } }` |
| `timeline.play { state in ... }` | `timeline.play().onCompletion { state in ... }` |

## 0.3.0 - 2026-12-05

기능은 그대로 두고 자주 쓰는 호출을 짧게 정리했어요. 0.2.0에서 deprecated로 둔 0.1.0 문법은 지웠고, 이번에 바꾼 완료 처리 문법은 deprecated 경고와 함께 남겨 두었다가 0.4.0에서 지워요.

### 추가

- **`Motion(_ properties: MotionProperty..., easing:duration:delay:)`**: 바꿀 Property를 배열 없이 나열해요. `Motion(.scale(from: 1, to: 1.1), easing: .spring(.basic))`처럼 써요. 서버나 디자인 도구에서 받은 `[MotionProperty]`는 지금처럼 `Motion(properties:easing:)`로 넘겨요.
- **`TargetID` 문자열 리터럴**: `TargetID` 자리에 문자열을 바로 써요. `Pulse(target: "hero-card") { ... }`는 `Pulse(target: TargetID("hero-card")) { ... }`와 같아요.

### 변경

- `PulseTarget`의 public init을 세 개로 모았어요. `PulseTarget(.hidden)`, `PulseTarget("이름")`, `PulseTarget(id:values:)`예요. `init(values:)`와 `init(id: TargetID, values:)`는 기본값이 있는 `init(id: TargetID? = nil, values: MotionValues = MotionValues())` 하나가 되었고, 기존 호출은 그대로 컴파일돼요.
- `PulseTarget(id: "이름")`은 리터럴이 `TargetID`가 되어 다시 경고 없이 컴파일돼요. 문서에서는 `@PulseTarget("이름")`을 써요.
- `TargetID.init`을 함수 참조로 넘기는 코드(`names.map(TargetID.init)`)는 리터럴 init과 겹쳐 모호하다는 오류가 나요. `names.map { TargetID($0) }`로 쓰거나 `let ids: [TargetID] = ["a", "b"]`처럼 리터럴 배열로 바꾸세요.

### 삭제

0.2.0에서 deprecated였던 문법이에요.

| 지운 문법 | 대신 쓸 문법 |
| --- | --- |
| `AnimateEffect.bounce.play(on: card)` | `card.play(.bounce)` |
| `AnimateTransition.slide.play(on: card)` | `card.play(.slide)` |
| `AnimateEffect.pulse` | `AnimateEffect.pop` |
| `PulseTarget(id: String)` | `@PulseTarget("이름")` · `PulseTarget("이름")` |
| `.pulseOnAppear(.hidden) { ... }` | `.pulseOnAppear { ... }` |

### Deprecated

0.4.0에서 지워요.

| 0.2.0 | 0.3.0 |
| --- | --- |
| `pulse.play(completion: { state in ... })` | `pulse.play().onCompletion { state in ... }` |
| `timeline.play(completion: { state in ... })` | `timeline.play().onCompletion { state in ... }` |

재생이 끝나기를 기다릴 때는 `await playback.completion`도 써요. Target · Pulse · Timeline이 모두 같은 `PulsePlayback` 핸들을 돌려줘요.

### 0.2.0에서 옮기기

| 0.2.0 | 0.3.0 |
| --- | --- |
| `Motion(properties: [.scale(from: 1, to: 1.1)], easing: .spring(.basic))` | `Motion(.scale(from: 1, to: 1.1), easing: .spring(.basic))` |
| `Pulse(target: TargetID("hero-card")) { ... }` | `Pulse(target: "hero-card") { ... }` |
| `pulse.play(completion: { ... })` | `pulse.play().onCompletion { ... }` |

왼쪽 문법 중 `Motion(properties:)`와 `TargetID("…")`는 계속 그대로 컴파일돼요.

## 0.2.0 - 2026-12-05

Target을 주어로 재생하는 문법으로 정리했어요. 0.1.0 문법은 deprecated 경고와 함께 그대로 컴파일되고, 다음 마이너 버전에서 지워요.

### 추가

- **`target.play`**: Target에 바로 재생을 요청해요. 멈추기(`cancel()`), 상태(`isPlaying`)와 같은 주어를 써요.
  - `card.play { ... }`: Motion Builder를 재생해요.
  - `card.play(.bounce)`, `card.play(.slide.reversed)`: Preset을 재생해요.
  - `playCount`, `direction`, `interruption`, `variables`를 함께 넘겨요.
- **`@PulseTarget("이름")`**: 이름으로도 가리키는 Target을 만들어요. `@PulseTarget("이름", .hidden)`도 돼요.
- **`.pulse(trigger:target:)` · `.pulseOnAppear(target:)`**: modifier에 직접 선언한 Target을 넘기면 밖에서 `isPlaying`과 `cancel()`을 쓸 수 있어요.

### 변경

- `.pulseOnAppear`와 `.pulse(trigger:playsOnAppear: true)`는 첫 body부터 첫 Motion의 시작값으로 그려요. `.hidden`을 넘기지 않아도 완성 상태가 먼저 보이지 않아요.
- `AnimateEffect.pulse`의 이름을 `AnimateEffect.pop`으로 바꿨어요.

### Deprecated

| 0.1.0 | 0.2.0 |
| --- | --- |
| `AnimateEffect.bounce.play(on: card)` | `card.play(.bounce)` |
| `AnimateTransition.slide.play(on: card)` | `card.play(.slide)` |
| `AnimateEffect.pulse` | `AnimateEffect.pop` |
| `PulseTarget(id: "이름")` | `@PulseTarget("이름")` · `PulseTarget("이름")` |
| `.pulseOnAppear(.hidden) { ... }` | `.pulseOnAppear { ... }` |

`@State var card = PulseTarget()`도 계속 동작하지만 문서에서는 `@PulseTarget`만 써요.

## 0.1.0 - 2026-12-05

첫 버전이에요.

### 추가

- **이징 토큰**: Bezier(`ease`, `out`, `expo`, `back`)와 Spring(`quick`, `basic`, `small`, `medium`, `large`, `slow`)을 제공해요.
- **Motion**: Property 다섯 가지(`opacity`, `scale`, `translateX`, `translateY`, `rotation`)를 Easing · 재생 시간 · 지연 시간과 묶어요. `reversed`로 거꾸로 만들 수 있어요.
- **Variable**: Property 값에 `.variable("이름")`을 쓰고, `resolving(_:)`이나 `play(variables:)`로 재생할 때 값을 넘겨요.
- **Pulse와 Timeline**: Target 하나의 Motion 순서와 여러 Pulse의 시간 관계(`serial`, `parallel`, `stagger`)를 설명하고, `makeSchedule()`로 시간표를 계산해요.
- **재생 정책**: `playCount`(정수 또는 `.infinite`), `direction`(`.normal`, `.reverse`, `.alternate`), `interruption`(`.replace`, `.ignore`)을 정해요.
- **햅틱**: Motion Builder 안에 `Haptic`을 쓰면 앞 Motion이 끝나는 시각에 울려요.
- **Preset**: `AnimateTransition`(`fade`, `scale`, `slide`)과 `AnimateEffect`(`pulse`, `bounce`, `wiggle`, `shiver`, `float`)를 제공해요.
- **SwiftUI 재생**:
  - `.pulse(trigger:)` · `.pulseOnAppear`, `@PulseTarget` · `PulseTarget()` · `TargetID`로 View에 Motion을 연결해요.
  - 재생 시각은 화면에 그려진 프레임으로 정해요. 화면 진입 중에도 처음부터 재생돼요.
- **SwiftUI Transition**: `.transition(.pulse(.slide))`로 `if`로 넣고 빼는 View에 등장 · 퇴장 Motion을 재생해요.
- **재생 핸들 `PulsePlayback`**: `pause()`, `resume()`, `seek(to:)`, `cancel()`, `progress`, 완료 콜백(`onCompletion`, `await completion`, `play(completion:)`)을 제공해요.
- **동작 줄이기**: 기기 설정을 따라 위치 · 크기 · 회전은 끝 상태로 그리고 불투명도만 재생해요. `.pulseReduceMotion(_:)`으로 바꿀 수 있어요.
- **Pulse Spec**: `PulseSpec`으로 `Pulse`와 `Timeline`을 schemaVersion 1 JSON으로 쓰고 읽어요.
- **문서와 검사**:
  - PulseCore와 Pulse에 DocC 카탈로그가 있어요.
  - CI에서 다음을 돌려요.
    - 패키지 빌드와 테스트
    - PulseCore 금지 문자열 검사
    - 데모 빌드
    - DocC 빌드
