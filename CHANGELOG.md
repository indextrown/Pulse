# CHANGELOG

Pulse의 버전별 변경 내용이에요. 버전은 [Semantic Versioning](https://semver.org/lang/ko/)을 따르고, 1.0 전에는 마이너 버전에서 공개 API가 바뀔 수 있어요.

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
