# Core v3 Spike Tools

`docs/core-v3-tech-spec.html` 07절 스파이크에서 쓰는 녹화 분석 도구입니다. 데모 앱 타깃에는 포함되지 않습니다.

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
   - 이어지는 프레임에서 `t`가 34ms보다 크게 건너뛰면 재생 중 끊김입니다.

## 로그

앱 로그는 `subsystem == "Pulse.Spike"`로 남습니다. 실행마다 다음 줄이 찍힙니다.

- `rule steadyCadence|nextFrame`: 이번 재생의 원점 규칙
- `first-frame`, `all-presented`, `origin` 또는 `origin-wait-cap`: 탭 이후 시각(ms)
- `frames(tap+ms)`: 처음 40개 프레임의 시각
