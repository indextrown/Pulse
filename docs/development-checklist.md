---
title: Pulse 개발 체크리스트
description: Pulse의 구현 단계와 각 단계의 완료 기준을 관리합니다.
---

# Pulse 개발 체크리스트

이 문서는 Pulse의 다음 개발 순서를 관리합니다. 각 단계를 끝낼 때 테스트, 데모, 문서가 같은 상태를 설명하는지 함께 확인합니다.

## 개발 원칙

- Core Model은 SwiftUI, UIKit 같은 플랫폼 UI 객체를 직접 참조하지 않습니다.
- 새로운 공개 API는 실제 사용 사례와 테스트를 먼저 확인한 뒤 추가합니다.
- 한 단계는 하나의 책임만 추가합니다.
- 기능을 추가하면 단위 테스트와 README의 구현 범위를 함께 갱신합니다.

## 완료한 단계

- [x] 의미 기반 Bezier와 Spring Easing Token을 정의합니다.
- [x] Easing을 SwiftUI `Animation`으로 변환합니다.
- [x] `Motion`으로 Property, Easing, Duration, Delay를 설명합니다.
- [x] `Pulse`로 `TargetID`와 순서가 있는 Motion을 묶습니다.
- [x] `PulseSchedule`로 Motion의 실제 시작·종료 시점을 계산합니다.
- [x] 유효하지 않은 Motion 설명을 시간표 생성 단계에서 검증합니다.
- [x] Easing 비교 데모와 Bezier·Spring 왕복 데모를 만듭니다.
- [x] `PulseTarget`을 `@State`와 `@PulseTarget` 두 방식으로 선언합니다.
- [x] `.pulseTarget(_:)`으로 SwiftUI View와 Target 상태를 연결합니다.
- [x] `@PulseTarget(.hidden)`으로 진입 Motion의 최초 렌더링 깜빡임을 방지합니다. 자세한 동작은 [Timeline 최초 진입 애니메이션 동기화](timeline-initial-playback-troubleshooting.md)에서 설명합니다.
- [x] Motion Builder와 `Pulse.play()`로 기본 재생 API를 단순화합니다.
- [x] Timeline의 Serial, Parallel, Stagger 시간 관계를 계산합니다.
- [x] `Timeline.play()`로 여러 SwiftUI Target을 하나의 시간표에서 재생합니다.

## 1. SwiftUI Renderer MVP

목표는 `PulseSchedule`을 실제 SwiftUI 상태 변화로 실행하는 것입니다. 이 단계에서는 하나의 Target과 `opacity`, `scale`, `translateX`, `translateY`만 지원합니다.

- [x] `PulseTarget`으로 `TargetID`와 SwiftUI 상태를 연결합니다.
- [x] Core에서 `MotionProperty`의 시작값과 끝값을 `MotionValues`로 해석합니다.
- [x] `MotionProperty`의 시작값과 끝값을 SwiftUI 상태에 적용합니다.
- [x] 데모에서 `PulseSchedule`의 시작 시점에 맞춰 Motion을 순서대로 실행합니다.
- [x] 데모에서 같은 Target을 다시 재생할 때 시작값으로 초기화합니다.
- [x] 하나의 Pulse가 두 Motion을 선언한 순서대로 시간표를 만드는 단위 테스트를 추가합니다.
- [x] 두 Target 선언 방식에 같은 Property 변화를 적용하는 데모 화면을 추가합니다.

완료 기준: 카드 하나가 두 Motion을 선언한 순서대로 재생하고, 마지막 Property 값에서 멈춥니다.

## 2. 재생 중단과 다시 재생하기

목표는 실행 중인 Pulse를 안전하게 다시 시작하거나 멈추는 최소 동작을 만드는 것입니다.

- [x] Renderer가 실행 중인 Target을 추적합니다.
- [x] 같은 Target에서 다시 재생할 때 이전 재생을 취소하고 처음부터 시작하는 정책을 정합니다.
- [x] 최소 `cancel()` 동작을 설계하고 테스트합니다.
- [x] 데모에서 재생 중 다시 Replay를 눌렀을 때 최신 재생만 남게 합니다.
- [x] 기본 SwiftUI 사용 코드에서 `PulsePlayer` 상태 관리를 감춥니다.
- [x] `PulseTarget.cancel()`로 Target 중심의 취소 API를 제공합니다.

`pause`, `resume`, `seek`는 시간 진행 상태를 별도로 모델링해야 하므로 실제 필요 사례가 생길 때 추가합니다.

완료 기준: 실행 중인 Pulse를 다시 재생해도 이전 실행이 남아 상태를 덮어쓰지 않습니다.

## 3. Timeline과 SwiftUI Playback

목표는 여러 Pulse의 시간 관계를 플랫폼과 독립적으로 계산하고 SwiftUI Target에서 같은 시간표를 실행하는 것입니다.

- [x] `serial`, `parallel`, `stagger`의 최소 모델을 정의합니다.
- [x] 중첩된 Timeline의 시작·종료 시점을 계산합니다.
- [x] 같은 Target을 동시에 제어하는 충돌을 시간표 생성 단계에서 감지합니다.
- [x] Serial, Parallel, Stagger와 중첩 조합을 단위 테스트합니다.
- [x] Timeline 시간표를 Target별 Motion 트랙으로 재생합니다.
- [x] Timeline Replay가 이전에 예약한 Motion을 취소합니다.
- [x] `PulseTarget.cancel()`이 해당 Target의 Timeline 트랙을 멈춥니다.
- [x] Timeline 결과를 확인하는 데모를 추가합니다.

완료 기준: 여러 Target의 시작 시점과 종료 시점이 선언한 Timeline 규칙과 일치하고, 다시 재생하거나 취소해도 이전 예약 작업이 남지 않습니다.

## 4. Preset

목표는 화면마다 같은 Motion을 다시 쓰지 않도록 재사용 가능한 묶음을 제공하는 것입니다.

- [x] `AnimateTransition`과 `AnimateEffect`의 책임을 구분합니다.
- [x] `slide`, `scale`, `fade`처럼 가장 작은 Transition Preset부터 추가합니다.
- [x] Preset이 하나 이상의 `Motion`으로 풀리는지 테스트합니다.
- [x] 데모에서 Preset과 원본 Motion의 결과를 비교합니다.
- [ ] 기본 상태로 돌아오는 최소 `AnimateEffect` Preset을 추가합니다.

완료 기준: Feature 코드는 숫자 기반 애니메이션 대신 의미 기반 Preset을 선택할 수 있습니다.

## 5. Haptic과 Pulse Spec

목표는 플랫폼별 실행과 외부 도구 연결을 위한 공통 표현을 준비하는 것입니다.

- [ ] Haptic을 Property가 아닌 시간축 이벤트로 모델링합니다.
- [ ] Pulse Spec에 필요한 최소 필드와 버전 정책을 정합니다.
- [ ] Swift 모델과 Pulse Spec 사이의 변환을 테스트합니다.
- [ ] 실제 디자인 도구 또는 다른 플랫폼 연동 요구가 생기기 전에는 범위를 확장하지 않습니다.

완료 기준: Core Model을 플랫폼에 종속되지 않은 데이터로 표현할 수 있습니다.

## 마무리 점검

- [ ] `swift test`가 통과합니다.
- [ ] 데모에서 새 동작을 직접 확인합니다.
- [ ] README의 현재 구현 범위를 갱신합니다.
- [ ] 공개 타입에는 책임과 사용 조건을 설명하는 문서화 주석을 추가합니다.
- [ ] 구현되지 않은 기능을 지원한다고 문서에 쓰지 않습니다.
