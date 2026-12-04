//
//  MotionFeaturesView.swift
//  PulseDemo
//

import SwiftUI
import Pulse

/// AnimateEffect와 Haptic, SwiftUI Transition과 퇴장 Motion, 재생 정책, Variable, Pulse Spec, 동작 줄이기를 한 화면에서 확인합니다.
@MainActor
struct MotionFeaturesView: View {
    @PulseTarget private var effectTarget
    @PulseTarget(.hidden) private var exitTarget
    @PulseTarget private var policyTarget
    @PulseTarget private var variableTarget

    @State private var isTransitionCardShown = true
    @State private var isCardShown = true
    @State private var floatPlayback: PulsePlayback?
    @State private var reducesMotion = false
    @State private var selectedScale = 1.3
    @State private var specTarget = PulseTarget(id: "spec-card")

    var body: some View {
        PreviewCanvas {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    effectSection
                    exitSection
                    policySection
                    variableSection
                    specSection
                    Toggle("동작 줄이기 강제(.always)", isOn: $reducesMotion)
                        .foregroundStyle(.white)
                }
                .padding(24)
            }
        }
        .pulseReduceMotion(reducesMotion ? .always : .automatic)
        .navigationTitle("Motion Features")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    // MARK: - AnimateEffect + Haptic

    private var effectSection: some View {
        section("AnimateEffect · Haptic") {
            card("effect", color: .orange)
                .pulseTarget(effectTarget)

            HStack {
                effectButton("pulse", .pulse, haptic: .selection)
                effectButton("bounce", .bounce, haptic: .impact(.light))
                effectButton("wiggle", .wiggle, haptic: .impact(.medium))
                effectButton("shiver", .shiver, haptic: .error)
            }
        }
    }

    private func effectButton(_ title: String, _ effect: AnimateEffect, haptic: Haptic) -> some View {
        Button(title) {
            Pulse(target: effectTarget) {
                haptic
                effect
            }
            .play()
        }
        .buttonStyle(.bordered)
    }

    // MARK: - SwiftUI Transition + 퇴장

    private var exitSection: some View {
        section("등장 · 퇴장") {
            HStack(spacing: 12) {
                VStack(spacing: 12) {
                    ZStack {
                        if isTransitionCardShown {
                            card(".transition", color: .mint, width: 150)
                                .transition(.pulse(.slide))
                        }
                    }
                    .frame(height: 112)

                    Button(isTransitionCardShown ? "빼기" : "넣기") {
                        isTransitionCardShown.toggle()
                    }
                }

                VStack(spacing: 12) {
                    ZStack {
                        if isCardShown {
                            card("reversed", color: .teal, width: 150)
                                .pulseTarget(exitTarget)
                                .onAppear {
                                    AnimateTransition.slide.play(on: exitTarget)
                                }
                        }
                    }
                    .frame(height: 112)

                    Button(isCardShown ? "퇴장 후 제거" : "다시 넣기") {
                        if isCardShown {
                            AnimateTransition.slide.reversed.play(on: exitTarget).onCompletion { state in
                                if state == .finished {
                                    isCardShown = false
                                }
                            }
                        } else {
                            isCardShown = true
                        }
                    }
                }
            }
            .buttonStyle(.bordered)
        }
    }

    // MARK: - 재생 정책

    private var policySection: some View {
        section("재생 정책") {
            card("policy", color: .indigo)
                .pulseTarget(policyTarget)

            HStack {
                Button("3회 왕복") {
                    Pulse(target: policyTarget, playCount: 3, direction: .alternate) {
                        Motion(properties: [.scale(from: 1, to: 1.12)], easing: .bezier(.ease), duration: 0.2)
                    }
                    .play()
                }

                Button(floatPlayback == nil ? "float 반복" : "멈추기") {
                    if let floatPlayback {
                        floatPlayback.cancel()
                        self.floatPlayback = nil
                    } else {
                        floatPlayback = Pulse(target: policyTarget, playCount: .infinite) {
                            AnimateEffect.float
                        }
                        .play()
                    }
                }

                Button("무시 정책") {
                    // 재생 중이면 이 요청은 무시됩니다.
                    Pulse(target: policyTarget, interruption: .ignore) {
                        AnimateEffect.wiggle
                    }
                    .play()
                }
            }
            .buttonStyle(.bordered)
        }
    }

    // MARK: - Variable

    private var variableSection: some View {
        section("Variable") {
            card("scale ×\(selectedScale.formatted(.number.precision(.fractionLength(1))))", color: .purple)
                .pulseTarget(variableTarget)

            HStack {
                Slider(value: $selectedScale, in: 1.1...1.6, step: 0.1)

                Button("재생") {
                    Pulse(target: variableTarget) {
                        Motion(properties: [.scale(from: 1, to: .variable("selectedScale"))], easing: .bezier(.out), duration: 0.15)
                        Motion(properties: [.scale(from: .variable("selectedScale"), to: 1)], easing: .spring(.medium))
                    }
                    .play(variables: ["selectedScale": selectedScale])
                }
                .buttonStyle(.bordered)
            }
        }
    }

    // MARK: - Pulse Spec

    /// 디자인 도구나 서버가 보낸 JSON이라고 가정한 Pulse Spec입니다.
    private static let specJSON = """
    {
      "schemaVersion": 1,
      "type": "pulse",
      "target": "spec-card",
      "motions": [
        { "easing": "bezier.out", "duration": 0.2, "properties": { "rotation": { "from": 0, "to": -8 }, "scale": { "from": 1, "to": 1.1 } } },
        { "easing": "spring.large", "properties": { "rotation": { "from": -8, "to": 0 }, "scale": { "from": 1.1, "to": 1 } } }
      ],
      "haptics": [{ "haptic": "success", "afterMotionCount": 1 }]
    }
    """

    private var specSection: some View {
        section("Pulse Spec") {
            card("spec-card", color: .green)
                .pulseTarget(specTarget)

            Button("JSON 읽어 재생") {
                guard case .pulse(let pulse) = try? PulseSpec(json: Data(Self.specJSON.utf8)) else {
                    return
                }
                pulse.play()
            }
            .buttonStyle(.bordered)
        }
    }

    // MARK: - Layout

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.caption.monospaced())
                .foregroundStyle(.white.opacity(0.7))
            content()
        }
    }

    private func card(_ title: String, color: Color, width: CGFloat = 220) -> some View {
        RoundedRectangle(cornerRadius: 24)
            .fill(color.gradient)
            .frame(width: width, height: 112)
            .overlay(alignment: .bottomLeading) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(18)
            }
            .frame(maxWidth: .infinity)
    }
}

#Preview {
    NavigationStack {
        MotionFeaturesView()
    }
}
