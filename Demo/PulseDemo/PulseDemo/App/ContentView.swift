//
//  ContentView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/6/26.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink(value: DemoDestination.coreV3Spike) {
                    CustomLabel(
                        title: "Core v3 Spike",
                        caption: "렌더 프레임 원점 규칙을 화면 전환별로 검증합니다.",
                        shape: Color.red.gradient
                    )
                }

                NavigationLink(value: DemoDestination.motionFeatures) {
                    CustomLabel(
                        title: "Motion Features",
                        caption: "Effect, 퇴장, 재생 정책, Haptic, 동작 줄이기를 확인합니다.",
                        shape: Color.orange.gradient
                    )
                }

                NavigationLink(value: DemoDestination.easingCatalog) {
                    CustomLabel(
                        title: "Easing Catalog",
                        caption: "모든 Easing Token을 한 화면에서 비교합니다.",
                        shape: Color.blue.gradient
                    )
                }

                NavigationLink(value: DemoDestination.bezierPreview) {
                    CustomLabel(
                        title: "Bezier Preview",
                        caption: "Bezier Token의 왕복 움직임을 비교합니다.",
                        shape: Color.yellow.gradient
                    )
                }

                NavigationLink(value: DemoDestination.springPreview) {
                    CustomLabel(
                        title: "Spring Preview",
                        caption: "Spring Token의 속도와 반동을 비교합니다.",
                        shape: Color.cyan.gradient
                    )
                }

                NavigationLink(value: DemoDestination.pulsePreview) {
                    CustomLabel(
                        title: "Pulse Preview",
                        caption: "PulseSchedule을 실제 MotionValues로 재생합니다.",
                        shape: Color.purple.gradient
                    )
                }

                NavigationLink(value: DemoDestination.targetInitialState) {
                    CustomLabel(
                        title: "Target Initial State",
                        caption: "보이는 Target과 숨겨진 Target의 시작 차이를 비교합니다.",
                        shape: Color.orange.gradient
                    )
                }

                NavigationLink(value: DemoDestination.transitionPreset) {
                    CustomLabel(
                        title: "Transition Preset",
                        caption: "직접 작성한 Motion과 Preset의 결과를 비교합니다.",
                        shape: Color.indigo.gradient
                    )
                }

                NavigationLink(value: DemoDestination.timelinePreview) {
                    CustomLabel(
                        title: "Timeline Preview",
                        caption: "여러 Pulse의 순차·동시·간격 재생을 확인합니다.",
                        shape: Color.cyan.gradient
                    )
                }

                NavigationLink(value: DemoDestination.parallelTimelinePreview) {
                    CustomLabel(
                        title: "Timeline Preview · Parallel",
                        caption: "같은 화면을 Parallel과 Delay로 겹쳐 재생합니다.",
                        shape: Color.teal.gradient
                    )
                }

                NavigationLink(value: DemoDestination.successTimeline) {
                    CustomLabel(
                        title: "Success Timeline",
                        caption: "성공 화면의 요소가 단계적으로 나타나는 흐름을 확인합니다.",
                        shape: Color.green.gradient
                    )
                }

                NavigationLink(value: DemoDestination.parallelSuccessTimeline) {
                    CustomLabel(
                        title: "Success Timeline · Parallel",
                        caption: "같은 성공 화면을 겹치는 시간표로 재생합니다.",
                        shape: Color.mint.gradient
                    )
                }
            }
            .navigationTitle("Pulse Demo")
            .navigationDestination(for: DemoDestination.self) { destination in
                switch destination {
                case .motionFeatures:
                    MotionFeaturesView()

                case .coreV3Spike:
                    if #available(iOS 18.0, *) {
                        SpikeHubView()
                    }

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

                case .timelinePreview:
                    TimelinePreviewView()

                case .parallelTimelinePreview:
                    TimelinePreviewView(playbackStyle: .parallelWithDelay)

                case .successTimeline:
                    SuccessTimelineView()

                case .parallelSuccessTimeline:
                    SuccessTimelineView(playbackStyle: .parallelWithDelay)
                }
            }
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
    case coreV3Spike
    case motionFeatures
    case easingCatalog
    case bezierPreview
    case springPreview
    case pulsePreview
    case targetInitialState
    case transitionPreset
    case timelinePreview
    case parallelTimelinePreview
    case successTimeline
    case parallelSuccessTimeline
}

#Preview {
    ContentView()
}
