//
//  ContentView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI

struct ContentView: View {
    // `-perf-autorun` 실행 인자로 켜면 성능 측정 화면에서 바로 시작합니다(측정 절차는 docs/03_performance-measurement).
    @State private var path: [DemoDestination] = PerformanceMeasurementView.isAutorunRequested ? [.performanceMeasurement] : []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("README") {
                    link(.readmeTutorial)
                    link(.transitionShowcase)
                    link(.effectShowcase)
                    link(.conceptBezier)
                    link(.conceptSpring)
                    link(.conceptMotion)
                }

                Section("이징") {
                    link(.easingCatalog)
                    link(.bezierPreview)
                    link(.springPreview)
                }

                Section("Pulse") {
                    link(.pulsePreview)
                    link(.targetInitialState)
                    link(.transitionPreset)
                    link(.motionFeatures)
                }

                Section("Timeline") {
                    link(.timelinePreview)
                    link(.parallelTimelinePreview)
                    link(.successTimeline)
                    link(.parallelSuccessTimeline)
                }

                Section("검증") {
                    link(.coreV3Spike)
                    link(.performanceMeasurement)
                }
            }
            .navigationTitle("Pulse Demo")
            .navigationDestination(for: DemoDestination.self) { destination in
                switch destination {
                case .readmeTutorial:
                    ReadmeTutorialView()

                case .transitionShowcase:
                    TransitionShowcaseView()

                case .effectShowcase:
                    EffectShowcaseView()

                case .conceptBezier:
                    EasingConceptView(kind: .bezier)

                case .conceptSpring:
                    EasingConceptView(kind: .spring)

                case .conceptMotion:
                    MotionConceptView()

                case .easingCatalog:
                    EasingCatalogView()

                case .bezierPreview:
                    BezierPreviewView()

                case .springPreview:
                    SpringPreviewView()

                case .pulsePreview:
                    PulsePreviewView()

                case .targetInitialState:
                    PulseTargetInitialStateView()

                case .transitionPreset:
                    TransitionPresetView()

                case .motionFeatures:
                    MotionFeaturesView()

                case .timelinePreview:
                    TimelinePreviewView()

                case .parallelTimelinePreview:
                    TimelinePreviewView(playbackStyle: .parallelWithDelay)

                case .successTimeline:
                    SuccessTimelineView()

                case .parallelSuccessTimeline:
                    SuccessTimelineView(playbackStyle: .parallelWithDelay)

                case .coreV3Spike:
                    if #available(iOS 18.0, *) {
                        SpikeHubView()
                    }

                case .performanceMeasurement:
                    PerformanceMeasurementView()
                }
            }
        }
    }

    private func link(_ destination: DemoDestination) -> some View {
        NavigationLink(value: destination) {
            CustomLabel(
                title: destination.title,
                caption: destination.caption,
                shape: destination.color.gradient
            )
        }
    }
}

private struct CustomLabel<Style: ShapeStyle>: View {
    let title: String
    let caption: String
    let shape: Style

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)

                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: "rectangle.grid.2x2.fill")
                .foregroundStyle(shape)
        }
    }
}

private enum DemoDestination: Hashable {
    case readmeTutorial
    case transitionShowcase
    case effectShowcase
    case conceptBezier
    case conceptSpring
    case conceptMotion
    case easingCatalog
    case bezierPreview
    case springPreview
    case pulsePreview
    case targetInitialState
    case transitionPreset
    case motionFeatures
    case timelinePreview
    case parallelTimelinePreview
    case successTimeline
    case parallelSuccessTimeline
    case coreV3Spike
    case performanceMeasurement

    var title: String {
        switch self {
        case .readmeTutorial: "README Tutorial"
        case .transitionShowcase: "Showcase · Transition"
        case .effectShowcase: "Showcase · Effect"
        case .conceptBezier: "Concept · Bezier"
        case .conceptSpring: "Concept · Spring"
        case .conceptMotion: "Concept · Motion"
        case .easingCatalog: "Easing Catalog"
        case .bezierPreview: "Bezier Preview"
        case .springPreview: "Spring Preview"
        case .pulsePreview: "Pulse Preview"
        case .targetInitialState: "Target Initial State"
        case .transitionPreset: "Transition Preset"
        case .motionFeatures: "Motion Features"
        case .timelinePreview: "Timeline Preview"
        case .parallelTimelinePreview: "Timeline Preview · Parallel"
        case .successTimeline: "Success Timeline"
        case .parallelSuccessTimeline: "Success Timeline · Parallel"
        case .coreV3Spike: "Core v3 Spike"
        case .performanceMeasurement: "성능 측정"
        }
    }

    var caption: String {
        switch self {
        case .readmeTutorial: "README의 첫 애니메이션과 Motion 예제를 그대로 재생합니다."
        case .transitionShowcase: "README 예제 GIF용 등장 · 퇴장 화면입니다."
        case .effectShowcase: "README 예제 GIF용 Effect Preset 화면입니다."
        case .conceptBezier: "Bezier 토큰마다 진행 곡선과 움직임을 그립니다."
        case .conceptSpring: "Spring 토큰마다 진행 곡선과 움직임을 그립니다."
        case .conceptMotion: "Property, Motion 잇기, Haptic, 나타날 때 재생을 보여 줍니다."
        case .easingCatalog: "모든 Easing Token을 한 화면에서 비교합니다."
        case .bezierPreview: "Bezier Token의 왕복 움직임을 비교합니다."
        case .springPreview: "Spring Token의 속도와 반동을 비교합니다."
        case .pulsePreview: "Target을 선언하는 세 가지 방법으로 같은 Pulse를 재생합니다."
        case .targetInitialState: "보이는 Target과 숨겨진 Target의 시작 차이를 비교합니다."
        case .transitionPreset: "직접 작성한 Motion과 Preset, SwiftUI Transition을 비교합니다."
        case .motionFeatures: "Effect, 등장 · 퇴장, 재생 정책, Haptic, Variable, Pulse Spec을 확인합니다."
        case .timelinePreview: "여러 Pulse의 순차·동시·간격 재생을 확인합니다."
        case .parallelTimelinePreview: "같은 화면을 Parallel과 Delay로 겹쳐 재생합니다."
        case .successTimeline: "성공 화면의 요소가 단계적으로 나타나는 흐름을 확인합니다."
        case .parallelSuccessTimeline: "같은 성공 화면을 겹치는 시간표로 재생합니다."
        case .coreV3Spike: "화면 전환별 첫 진입 재생 시각을 측정합니다."
        case .performanceMeasurement: "Target N개 stagger의 프레임 간격과 원점까지 시간을 잽니다."
        }
    }

    var color: Color {
        switch self {
        case .readmeTutorial: .pink
        case .transitionShowcase: .indigo
        case .effectShowcase: .orange
        case .conceptBezier: .yellow
        case .conceptSpring: .cyan
        case .conceptMotion: .purple
        case .easingCatalog: .blue
        case .bezierPreview: .yellow
        case .springPreview: .cyan
        case .pulsePreview: .purple
        case .targetInitialState: .orange
        case .transitionPreset: .indigo
        case .motionFeatures: .pink
        case .timelinePreview: .cyan
        case .parallelTimelinePreview: .teal
        case .successTimeline: .green
        case .parallelSuccessTimeline: .mint
        case .coreV3Spike: .red
        case .performanceMeasurement: .gray
        }
    }
}

#Preview {
    ContentView()
}
