//
//  TransitionPresetView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/10/26.
//

import SwiftUI
import Pulse

@MainActor
struct TransitionPresetView: View {
    @PulseTarget(.hidden) private var rawFadeTarget
    @PulseTarget(.hidden) private var presetFadeTarget
    @PulseTarget(.hidden) private var rawScaleTarget
    @PulseTarget(.hidden) private var presetScaleTarget
    @PulseTarget(.hidden) private var rawSlideTarget
    @PulseTarget(.hidden) private var presetSlideTarget

    @State private var isTransitionShown = true

    private let fadeMotion = Motion(
        properties: [.opacity(from: 0, to: 1)],
        easing: .bezier(.out),
        duration: 0.25
    )

    private let scaleMotion = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .scale(from: 0.9, to: 1)
        ],
        easing: .spring(.basic)
    )

    private let slideMotion = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .translateY(from: 16, to: 0)
        ],
        easing: .bezier(.out),
        duration: 0.25
    )

    var body: some View {
        PreviewCanvas {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Transition Preset")
                            .font(.title2.bold())

                        Text("직접 작성한 Motion과 Preset, SwiftUI Transition을 비교합니다.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                    }

                    comparisonRow(
                        title: "Fade",
                        rawTarget: rawFadeTarget,
                        presetTarget: presetFadeTarget,
                        color: .blue
                    )

                    comparisonRow(
                        title: "Scale",
                        rawTarget: rawScaleTarget,
                        presetTarget: presetScaleTarget,
                        color: .purple
                    )

                    comparisonRow(
                        title: "Slide",
                        rawTarget: rawSlideTarget,
                        presetTarget: presetSlideTarget,
                        color: .cyan
                    )

                    transitionRow
                }
                .foregroundStyle(.white)
                .padding(24)
            }
        }
        .navigationTitle("Transition Preset")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Replay") {
                    playTransitions()
                }
            }
        }
        .onAppear {
            playTransitions()
        }
    }

    /// `if`로 View를 넣고 빼면 `.transition(.pulse(_:))`가 등장과 퇴장을 재생합니다.
    private var transitionRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(".transition(.pulse(...))")
                    .font(.headline.monospaced())

                Spacer()

                Button(isTransitionShown ? "빼기" : "넣기") {
                    isTransitionShown.toggle()
                }
                .buttonStyle(.bordered)
            }

            HStack(spacing: 12) {
                transitionCard(".fade", color: .blue, transition: .fade)
                transitionCard(".scale", color: .purple, transition: .scale)
                transitionCard(".slide", color: .cyan, transition: .slide)
            }
            .frame(height: 96)
        }
    }

    private func transitionCard(_ label: String, color: Color, transition: AnimateTransition) -> some View {
        ZStack {
            if isTransitionShown {
                RoundedRectangle(cornerRadius: 20)
                    .fill(color.gradient)
                    .overlay {
                        Text(label)
                            .font(.headline.monospaced())
                    }
                    .transition(.pulse(transition))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func comparisonRow(
        title: String,
        rawTarget: PulseTarget,
        presetTarget: PulseTarget,
        color: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)

            HStack(spacing: 12) {
                sampleCard(
                    label: "Motion",
                    target: rawTarget,
                    color: color
                )

                sampleCard(
                    label: "Preset",
                    target: presetTarget,
                    color: color
                )
            }
        }
    }

    private func sampleCard(
        label: String,
        target: PulseTarget,
        color: Color
    ) -> some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(color.gradient)
            .frame(maxWidth: .infinity, minHeight: 96)
            .overlay {
                Text(label)
                    .font(.headline.monospaced())
            }
            .pulseTarget(target)
    }

    private func playTransitions() {
        Timeline {
            parallel {
                Pulse(target: rawFadeTarget) {
                    fadeMotion
                }

                Pulse(target: presetFadeTarget) {
                    AnimateTransition.fade
                }

                Pulse(target: rawScaleTarget) {
                    scaleMotion
                }

                Pulse(target: presetScaleTarget) {
                    AnimateTransition.scale
                }

                Pulse(target: rawSlideTarget) {
                    slideMotion
                }

                Pulse(target: presetSlideTarget) {
                    AnimateTransition.slide
                }
            }
        }
        .play()
    }
}

#Preview {
    NavigationStack {
        TransitionPresetView()
    }
}
