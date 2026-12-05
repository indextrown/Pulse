---
name: motion-graph-gif
description: Pulse의 이징 진행 곡선 그래프 GIF나 README용 움직임 GIF를 끊김 없이 만든다. Pulse의 재생 계산(MotionTrack)으로 1/50초마다 값을 구해 SwiftUI View를 ImageRenderer로 프레임마다 그리고 ffmpeg로 GIF를 만든다. "이징 그래프 GIF 만들어줘", "새 토큰 GIF 추가해", "README GIF가 끊겨", "Effect · Transition 움직임을 GIF로" 같은 요청이나 docs/assets의 easing-*.gif · spring-*.gif · concept-*.gif를 고치거나 늘릴 때 쓴다.
---

# 움직임 · 이징 그래프 GIF 만들기

README의 `docs/assets/easing-*.gif`, `spring-*.gif`, `concept-play.gif`, `concept-transition.gif`, `concept-timeline.gif`, `concept-parallel.gif`는 이 방법으로 만들어요. Timeline은 `@testable import PulseCore`로 `MotionPlan.compile(PlaybackDefinitionSnapshot(timeline:))`을 만들고 `plan.sample(id, at:)`으로 Target마다 값을 구해요.

## 원리

- **녹화하지 않아요.** 시뮬레이터 녹화(`simctl io recordVideo`)는 바뀐 화면만 기록하고 부하가 있으면 0.2~0.4초씩 프레임을 잃어서 GIF가 끊겨 보여요. 앱은 매끈하게 그렸어도 녹화본이 끊겨요.
- **시각마다 값을 계산해요.** `MotionTrack(motions:)`(PulseCore, `package` 접근)이 재생 코어의 `MotionPlan.sample`로 시각 `t`의 `MotionValues`를 돌려줘요. 실제 재생과 같은 계산이라 곡선이 라이브러리 동작 그대로예요.
- **프레임마다 그려요.** `ImageRenderer`로 SwiftUI View를 `scale = 2`로 그려 PNG로 저장해요. 값은 `@testable import Pulse`의 `motionValues(_:)` modifier로 적용해서 라이브러리 렌더링과 같아요.
- **50fps로 묶어요.** GIF 프레임 지연은 1/100초 단위라 50fps(2/100초)가 간격이 고르게 떨어져요. 24 · 30fps는 지연이 3 · 4/100초로 섞여 미세하게 덜컥거려요.
- **한 주기만 그려요.** 프레임 0이 시작 상태(그래프 비어 있음, 상자 출발점)이고 마지막 프레임 다음이 다시 프레임 0이라 끊김 없이 반복돼요.

## 파일

| 파일 | 역할 |
| --- | --- |
| `Tests/PulseTests/ReadmeGIFRenderer.swift` | 프레임 렌더러. `PULSE_README_FRAMES` 환경 변수가 있을 때만 도는 테스트 Suite예요. 평소 `swift test`와 CI에서는 건너뛰어요 |
| `Scripts/render-readme-gifs.sh` | 렌더러를 돌리고 ffmpeg로 GIF를 만들어 `docs/assets/`에 저장해요 |
| `Demo/PulseDemo/PulseDemo/View/ReadmeConceptView.swift` | 같은 그래프를 앱에서 실시간으로 보는 데모 화면(Concept · Bezier / Spring / Motion). GIF 원본은 아니에요 |

## 다시 만들기

```sh
sh Scripts/render-readme-gifs.sh   # ffmpeg 필요. 약 40초
```

모든 GIF를 다시 만들어요. 결과를 확인할 때는 프레임 몇 장을 이어 붙여 봐요.

```sh
F=${TMPDIR:-/tmp}/pulse-readme-frames
ffmpeg -v error -y -i $F/easing-back/f0040.png -i $F/concept-play/f0120.png \
  -filter_complex "[0]scale=440:-1[a];[1]scale=440:-1[b];[a][b]vstack" /tmp/check.png
```

## 새 GIF 추가하기

1. `ReadmeGIFRenderer`에 `@Test` 함수를 하나 더해요. `render(file:duration:frame:)`에 파일 이름, 한 주기 길이(초), 시각 → View 클로저를 넘겨요.
2. 시각의 값은 `MotionTrack`으로 구해요.
   ```swift
   let track = MotionTrack(motions: AnimateEffect.wiggle.motions)
   try render(file: "concept-wiggle", duration: track.settleDuration + 0.5) { time in
       Bell().motionValues(track.values(at: time))
   }
   ```
3. 이징 그래프는 `renderEasing(file:token:caption:easing:duration:window:period:)`를 불러요. `window`는 그래프 가로축 길이(초), `period`는 반복 주기예요. 곡선은 1/240초 간격으로 표본을 떠서 매끈해요.
4. `sh Scripts/render-readme-gifs.sh`로 만들고 README에 `<img ... width="440">`으로 넣어요.

## 디자인 규칙

- 캔버스 폭 440pt, `scale = 2`(실제 880px). README에는 `width="440"`이나 표 칸 폭으로 넣어요.
- 배경 검정, 칸은 `Color(white: 0.06)` 둥근 사각형, 글자는 흰색. 코드 이름은 `.monospaced` 굵게, 설명은 12pt 흰색 65%.
- 그래프: 가로 시간, 세로 진행도. 세로 범위는 반동이 보이게 `-0.15...1.25`, 시작(0) · 끝(1)에 점선, 곡선은 cyan 2.5pt, 머리에 흰 점.
- 세로로 긴 휴대폰 화면 대신 가로로 납작하게 배치해요. 높이가 200pt를 넘으면 README에서 화면을 너무 차지해요.
- 한 GIF에는 한 가지만 보여 주고, 지금 무엇을 재생하는지 글자(코드 이름 · 상태)로 함께 보여 줘요.

## 주의

- `ImageRenderer`는 macOS 테스트에서 돌아서 글꼴이 macOS SF 계열로 그려져요. iOS 화면과 아주 조금 달라요.
- 테스트 Suite는 `#if os(macOS)` 안에 있어요. iOS 시뮬레이터 테스트에서는 컴파일되지 않아요.
- GIF가 커지면(600KB 이상) `palettegen`의 `max_colors`를 낮추거나 주기를 줄여요.
