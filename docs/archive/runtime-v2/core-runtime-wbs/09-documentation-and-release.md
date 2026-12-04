---
title: WBS-09 문서와 Release 준비
description: Runtime V2 구현이 끝난 뒤 README, 설계 문서, 트러블슈팅, API 주석과 Demo를 최종 코드에 맞게 정리합니다.
---

# WBS-09 문서와 Release 준비

## 요약

코드, 테스트, Demo, 사용자 문서가 하나의 Runtime 동작을 설명하도록 정리합니다. Legacy 타입과 임시 Feature Switch 설명을 제거하고, 공개 DSL은 내부 구조를 몰라도 사용할 수 있게 유지합니다. 이 단계는 Release를 실제 배포하지 않으며 Release 가능 상태를 확인합니다.

## 구현 결과

- README의 설치, 사용 예제, 현재 구현 범위가 최종 코드와 일치합니다.
- Core Philosophy의 실행 계층이 Compiler, Session, Scheduler, Renderer 책임을 정확히 설명합니다.
- 최초 진입 트러블슈팅 문서가 Presentation Gate 기준으로 최신화됩니다.
- 모든 공개 타입과 멤버의 문서화 주석이 실제 동작과 오류 정책을 설명합니다.
- Demo가 대표 DSL, 최초 표시, Replay, Cancel과 Timeline 관계를 검증합니다.
- WBS 상태와 구현 근거가 최종 결과를 가리킵니다.

## 선행 작업

- [WBS-08 Legacy Runtime 제거](08-legacy-runtime-removal.md)

Legacy가 남아 있는 동안 문서를 최종 Runtime 기준으로 먼저 바꾸지 않습니다. 삭제와 검증이 끝난 실제 코드를 근거로 문서를 갱신합니다.

## 설계서 참조

- [Pulse Motion System — Core Philosophy](../pulse-motion-system-core-philosophy.md)
- [Pulse Core Runtime Redesign Plan](../core-runtime-redesign-plan.md)
- [Timeline 최초 진입 애니메이션 동기화](../../../timeline-initial-playback-troubleshooting.md)
- [Pulse Core Runtime Redesign Plan의 구현 WBS](../core-runtime-redesign-plan.md#구현-wbs)

## 문서 역할

| 문서 | 독자의 질문 | 최종 역할 |
| --- | --- | --- |
| `README.md` | Pulse를 어떻게 설치하고 사용하나 | 사용자 중심 시작하기와 현재 지원 범위 |
| Core Philosophy | Pulse가 어떤 개념과 원칙으로 설계됐나 | 배경과 개념을 설명하는 기준 문서 |
| Core Runtime Redesign Plan | 내부 Runtime이 왜 이 구조인가 | 아키텍처와 핵심 불변 조건 설명 |
| Timeline Troubleshooting | 첫 진입 깜빡임은 왜 생겼고 어떻게 막나 | 문제, 원인, 현재 해결 구조 설명 |
| WBS Root | 구현 순서와 상태는 무엇인가 | Work Package 상태와 근거 링크 |
| WBS Detail | 각 단계는 어떻게 구현하고 검증했나 | 구현 Tech Spec과 완료 기록 |
| API Doc Comments | 이 타입과 멤버를 언제 어떻게 쓰나 | 코드 가까이에서 보는 정확한 참조 |

같은 상세 설명을 여러 문서에 복사하지 않습니다. README는 내부 타입을 나열하지 않고, Core Runtime 설계서는 사용법 튜토리얼을 반복하지 않습니다.

## 범위

- README 윤문과 구현 범위 갱신
- Core Philosophy의 Runtime 실행 계층 갱신
- Core Runtime Redesign Plan의 구현 후 상태 갱신
- Timeline Troubleshooting 최신화
- 공개 API 문서화 주석 점검
- Demo Caption과 화면 설명 갱신
- WBS 상태와 Evidence 링크 정리
- 링크, 코드 예제, 빌드와 테스트 검증
- Release Readiness Checklist

## 범위 밖

- 새 기능 추가
- 새 공개 API 설계
- Package Version 또는 Tag 임의 결정
- GitHub Release 발행
- App Store 또는 외부 배포
- UIKit, Android, Web 문서 작성
- 실제로 지원하지 않는 Haptic, Pulse Spec, AnimateEffect 확장 문서화

## 기술 설계

### README 갱신

README는 Pulse를 처음 사용하는 개발자가 다음 흐름으로 읽을 수 있게 유지합니다.

1. Pulse가 해결하는 문제
2. 요구 사항과 설치
3. 첫 Motion과 Pulse 만들기
4. Easing과 Motion 선택
5. SwiftUI Target 선언과 View 연결
6. Pulse와 Timeline 재생
7. Preset 사용
8. Demo와 테스트
9. 현재 구현 범위와 제한사항

Runtime V2 내부 타입은 README의 주제가 아닙니다. 다음 사용자 동작만 설명합니다.

- `@PulseTarget`과 직접 `PulseTarget` 생성의 차이
- `.visible`과 `.hidden`의 초기 표시 의미
- `Pulse.play()`와 `Timeline.play()`
- Replay가 이전 재생을 대체하는 정책
- Cancel이 현재값을 유지하는 정책
- Serial, Parallel, Stagger 관계
- Spring 기본 Duration과 Bezier 명시 Duration

README 코드 블록은 WBS-01 Compile Fixture에 같은 형태로 존재해야 합니다. 문서를 바꾸면 Fixture도 함께 바꿉니다.

### Core Philosophy 갱신

Core Philosophy의 개념 정의와 DSL 철학은 유지합니다. Runtime 구현 때문에 다음 개념의 의미를 바꾸지 않습니다.

- Property
- Easing
- Motion
- Target
- Pulse
- Timeline
- Preset

실행 계층을 설명하는 부분만 최종 구조에 맞춥니다.

```text
DSL Definition
  → Plan Compiler
  → Binding과 Lease
  → Presentation Gate
  → Playback Session과 Scheduler
  → Platform Renderer
  → Target Store와 View
```

각 계층은 무엇을 하는지뿐 아니라 무엇을 하지 않는지도 설명합니다. 예를 들어 Motion은 Task와 View를 소유하지 않고, Renderer는 Serial과 Parallel을 다시 해석하지 않습니다.

### Core Runtime Redesign Plan 갱신

기준 설계서는 구현 결과와 차이가 생긴 항목만 수정합니다.

- 작업명으로 쓴 타입을 실제 타입 이름으로 바꿉니다.
- 구현에서 달라진 Actor 격리와 소유권을 반영합니다.
- 측정으로 확정한 성능 기준과 Evidence를 연결합니다.
- 제거된 Legacy 진단은 역사적 배경임을 표시합니다.
- WBS에 있는 체크리스트나 상태를 다시 복사하지 않습니다.
- 의도적으로 미룬 최적화가 여전히 미뤄졌는지 확인합니다.

설계와 구현이 달라졌다면 문서를 구현에 억지로 맞추기 전에 차이가 승인된 결정인지 확인합니다. 핵심 불변 조건이 바뀌었다면 WBS-08 완료를 재검토합니다.

### Troubleshooting 갱신

현재 문서는 `onAppear`, Target별 준비 시점, 기존 Barrier를 설명합니다. 최종 문서는 다음 구조로 바꿉니다.

1. 증상: 완성 상태가 먼저 보이거나 Target별 시작 시점이 어긋납니다.
2. 원인: 초기값, Prime, Mount, Frame, Scheduler Origin 순서가 분리되지 않았습니다.
3. 해결: `.hidden` 초기값, Session Prime, 공유 Presentation Gate, 공통 Origin을 사용합니다.
4. 확인: Root, NavigationStack, Sheet, Tab, Replay에서 같은 순서를 확인합니다.
5. 구현 위치: 최종 Gate, Store, Renderer 파일을 연결합니다.
6. 제한: Layout과 비동기 데이터 준비는 Gate가 보장하지 않습니다.

ViewController Tree 탐색, `refreshCount`, Target별 DisplayLink를 현재 해결책처럼 남기지 않습니다. 필요하면 “이전 방식과 한계” 절에서 짧게 설명합니다.

### 공개 API 문서화 주석

`Sources/Pulse`의 모든 `public` 선언을 목록화하고 다음 내용을 확인합니다.

- 타입의 책임과 사용 시점
- 값의 단위와 기본값
- 초기값과 종료값 의미
- Actor 격리 또는 MainActor 요구
- Throwing API의 오류 조건
- Cancel과 Replay 정책
- Target 해제 시 동작
- 코드 예제가 실제로 컴파일되는지

내부 Runtime 타입도 복잡한 상태·소유권·동시성 계약이 있으면 `///` 주석을 추가합니다. 단순한 private Helper에는 이름을 반복하는 주석을 만들지 않습니다.

### 용어 표기

문서군에서 다음 표기를 통일합니다.

| 개념 | 표기 |
| --- | --- |
| 사용자 선언 언어 | DSL |
| 실행 한 번의 소유권 단위 | Playback Session 또는 Session |
| UI 연결 대상 | Target |
| Target의 내부 상태 저장소 | Target Store |
| 같은 Offset Motion 묶음 | Start Batch |
| 최초 표시 준비 | Presentation Gate |
| 절대 실행 시각 | Deadline |
| 다시 재생 | Replay |

코드 식별자는 원문 대소문자를 유지합니다. 설명에서 `스케줄`, `시간표`, `Plan`을 임의로 섞지 않고 공개 Schedule과 내부 Compiled Plan을 구분합니다.

### Demo 갱신

Demo 목록 Caption과 상세 화면 설명은 사용자가 무엇을 확인해야 하는지 말합니다. 내부 타입 이름이나 제거된 구현을 Caption에 노출하지 않습니다.

최종 Demo는 다음 항목을 포함합니다.

- Easing Catalog
- Bezier Preview
- Spring Preview
- Pulse Preview
- Target Initial State
- Transition Preset
- Timeline Preview · Serial
- Timeline Preview · Parallel
- Success Timeline · Serial
- Success Timeline · Parallel

Timeline과 Success 화면의 Replay 버튼, 첫 진입 자동 재생, Target 선언은 실제 README 예제와 같은 공개 DSL을 사용합니다.

### WBS 완료 기록

각 Work Package 문서에서 다음을 확인합니다.

- 구현 체크리스트가 실제 코드와 일치합니다.
- 검증 체크리스트에 테스트 또는 계측 근거가 연결됩니다.
- 미결정 사항이 해결됐거나 후속 Issue로 옮겨졌습니다.
- 완료 조건을 모두 통과했습니다.

루트 WBS 표의 상태를 완료 순서대로 갱신합니다. 구현하지 않은 항목을 문서 정리만으로 완료 처리하지 않습니다.

### 링크 검증

다음 링크를 정적으로 확인합니다.

- Markdown 상대 경로가 존재합니다.
- Heading Anchor가 실제 제목과 일치합니다.
- 삭제한 `development-checklist.md` 링크가 남지 않습니다.
- 삭제한 Legacy 파일을 현재 구현 위치로 안내하지 않습니다.
- README의 Demo 경로가 실제 프로젝트 경로와 일치합니다.
- GitHub Issue와 PR 링크가 유효한 작업을 가리킵니다.

저장소에 Markdown Link Checker가 없다면 `rg`와 파일 경로 검사로 내부 링크를 확인하고 외부 링크는 수동으로 확인합니다.

### Release Readiness

이 단계는 Version을 임의로 정하지 않습니다. Release 대상 Version이 따로 승인되면 다음 항목을 준비합니다.

- 변경 요약
- 공개 API 호환성 여부
- 내부 Runtime 교체와 사용자 영향
- 알려진 제한사항
- 테스트 환경과 결과
- 성능과 시각 회귀 Evidence
- 롤백 가능한 마지막 커밋

Tag 생성, GitHub Release 발행, 배포는 별도 승인 후 실행합니다.

## 예상 파일 변경

### 수정

- `README.md`
- `docs/pulse-motion-system-core-philosophy.md`
- `docs/core-runtime-redesign-plan.md`
- `docs/timeline-initial-playback-troubleshooting.md`
- `docs/core-runtime-redesign-plan.md`의 구현 WBS
- 완료한 각 WBS 문서
- `Sources/Pulse/**/*.swift`의 공개·핵심 내부 타입 문서화 주석
- Demo 화면의 사용자 설명

### 추가

- Release Version이 승인된 경우에만 Release Note 또는 Changelog 문서를 검토합니다.

### 삭제

- 제거된 Legacy 구현만 설명하는 중복 문서
- 임시 Benchmark 또는 전환 절차가 더 이상 필요 없고 Evidence로도 가치가 없는 경우 해당 임시 문서

삭제 전 다른 문서의 링크와 역사적 가치 여부를 확인합니다.

## 구현 체크리스트

- [ ] README 코드와 Compile Fixture를 대조합니다.
- [ ] README의 현재 구현 범위와 제한사항을 갱신합니다.
- [ ] Core Philosophy의 실행 계층을 최종 Runtime으로 갱신합니다.
- [ ] Core Runtime 설계서의 작업명과 실제 타입을 대조합니다.
- [ ] Troubleshooting을 Presentation Gate 기준으로 다시 씁니다.
- [ ] 모든 공개 선언의 문서화 주석을 점검합니다.
- [ ] 핵심 내부 타입의 상태·소유권·Actor 주석을 점검합니다.
- [ ] Demo Caption과 화면 설명을 실제 확인 동작에 맞춥니다.
- [ ] WBS 체크리스트와 상태를 구현 근거로 갱신합니다.
- [ ] 미결정 사항을 해결하거나 후속 Issue로 이동합니다.
- [ ] 내부·외부 문서 링크를 확인합니다.

## 검증 체크리스트

- [ ] `swift test`가 통과합니다.
- [ ] Clean Build가 성공합니다.
- [ ] README의 Swift 코드가 Compile Fixture와 일치합니다.
- [ ] 공개 API 이름과 시그니처가 문서 예제와 일치합니다.
- [ ] 제거된 Legacy Symbol을 현재 구조로 설명하는 문장이 없습니다.
- [ ] `development-checklist.md`를 참조하는 링크가 없습니다.
- [ ] WBS 루트의 모든 완료 상태가 실제 Evidence를 가리킵니다.
- [ ] Demo 네 Timeline 화면의 첫 진입과 Replay를 수동 확인합니다.
- [ ] Release Version, Tag, 배포를 승인 없이 생성하지 않았습니다.

## 완료 조건

- 사용자 문서만 읽어도 현재 지원 범위와 공개 DSL을 정확히 사용할 수 있습니다.
- 설계 문서만 읽어도 Runtime의 책임, 데이터 흐름, 불변 조건과 미룬 범위를 이해할 수 있습니다.
- 문제 해결 문서가 실제 Presentation Gate 구현과 같은 원인을 설명합니다.
- 코드 주석, README, Demo, Test가 서로 다른 API나 동작을 주장하지 않습니다.
- 모든 Work Package의 완료 근거와 남은 후속 작업을 추적할 수 있습니다.
- Release 발행 전 필요한 정보가 준비됐지만 승인되지 않은 배포 작업은 실행하지 않습니다.

## 롤백

문서가 실제 구현과 다르다고 확인되면 코드가 아니라 잘못된 문서 변경을 먼저 되돌립니다. 핵심 설계 차이가 발견되면 WBS-08 완료 판정을 다시 열고, 해당 구현 Work Package에서 코드와 계약을 재검토합니다.

## 미결정 사항

- Release Version과 Tag는 사용자 또는 Release 계획의 별도 승인이 필요합니다.
- Changelog 형식은 저장소에 공식 형식이 생기기 전까지 새로 정하지 않습니다.
- API Reference 생성 도구와 호스팅 위치는 실제 배포 요구가 생길 때 별도 Work Package로 다룹니다.
