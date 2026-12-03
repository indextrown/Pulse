# Core v3 Spike Tools

데모 앱의 Core v3 Spike 화면(Push, Zoom 전환, Sheet, Tab 전환, 조건부 삽입)을 녹화해 원점 규칙을 확인하는 분석 도구입니다. `docs/01_core-v3-rebuild/tech-spec.md`의 8단계(R13) 실기기 확인에 씁니다. 데모 앱 타깃에는 포함되지 않습니다.

## 준비

```bash
cd Demo/PulseDemo/SpikeTools
swiftc -O frames.swift -o frames
swiftc -O find-transition.swift -o find-transition
```

빌드 결과물(`frames`, `find-transition`)은 커밋하지 않습니다.

## 녹화 얻기

- 실기기: 제어 센터의 화면 기록으로 녹화한 뒤 AirDrop으로 Mac에 옮깁니다. 60fps로 저장되므로 120Hz 프레임 사이는 보이지 않습니다.
- Simulator: `xcrun simctl io <UDID> recordVideo --codec h264 --force out.mp4` 를 실행하고, 끝낼 때 Ctrl+C를 누릅니다.

## 분석

1. 전환이 시작되는 대략의 시각을 찾습니다.

   ```bash
   ./find-transition out.mp4
   ```

2. 그 근처를 1/60초 간격으로 잘라 contact sheet를 만듭니다.

   ```bash
   ./frames out.mp4 sheet-out 1.30 1.70 0.0167
   ```

3. `sheet-out/sheet.png`에서 화면 위쪽 노란 숫자 `tap+… t=…`를 읽습니다.
   - 목적지가 처음 보인 프레임의 `t`가 `armed`이거나 1프레임 이하이면 앞부분 손실이 없습니다.
   - 이웃 프레임에서 `tap+`는 크게 늘었는데 `t`는 34ms 이하로 늘었다면 앱의 프레임이 끊긴 것입니다. 원점 이후 한 프레임에 더하는 시간은 1/30초를 넘지 않아 애니메이션은 건너뛰지 않고 늦어집니다.

## 화면 위 계측 문자열

Spike 화면 위쪽의 노란 문자열은 `tap+NNNN  t=NNNN` 형식입니다. 앱 로그는 남기지 않습니다.

- `tap+`: 화면 전환을 일으킨 탭(또는 Replay · Insert · 두 번째 탭) 이후 시간(ms)입니다.
- `t`: 재생 시각(ms)입니다. `PulsePlayback.progress × 시간표 길이`로 계산합니다. 원점 전이면 `armed`, 끝나면 시간표 길이(1120)에 머뭅니다.
- 한 프레임에 `t`는 최대 34ms(1/30초) 늘어납니다. 이웃 프레임 사이에서 `tap+`와 `t`가 똑같이 크게 건너뛰면 앱은 프레임을 그렸지만 녹화가 빠뜨린 것입니다.
