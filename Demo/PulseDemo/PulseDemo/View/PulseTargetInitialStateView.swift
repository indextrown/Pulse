//
//  PulseTargetInitialStateView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/10/26.
//

import SwiftUI
import Pulse

@MainActor
struct PulseTargetInitialStateView: View {
    @PulseTarget private var visibleTarget
    @PulseTarget(.hidden) private var hiddenTarget

    private let visibleChange = Motion(
        properties: [
            .translateX(from: 0, to: 24)
        ],
        easing: .spring(.small)
    )

    private let hiddenEntrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .scale(from: 0.9, to: 1),
            .translateY(from: 16, to: 0)
        ],
        easing: .spring(.basic)
    )

    var body: some View {
        PreviewCanvas {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Target Initial State")
                            .font(.title2.bold())

                        Text("처음부터 보이는 Target과 Motion을 시작할 때 나타나는 Target을 비교합니다.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                    }

                    targetExample(
                        declaration: "@PulseTarget",
                        description: "이미 보이는 View의 상태를 바꿉니다.",
                        color: .blue,
                        target: visibleTarget
                    )

                    targetExample(
                        declaration: "@PulseTarget(.hidden)",
                        description: "첫 Motion과 함께 View가 나타납니다.",
                        color: .orange,
                        target: hiddenTarget
                    )
                }
                .foregroundStyle(.white)
                .padding(24)
            }
        }
        .navigationTitle("Target Initial State")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Replay") {
                    playExamples()
                }
            }
        }
        .onAppear {
            playExamples()
        }
    }

    private func targetExample(
        declaration: String,
        description: String,
        color: Color,
        target: PulseTarget
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(declaration)
                .font(.caption.monospaced())
                .foregroundStyle(color)

            Text(description)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))

            RoundedRectangle(cornerRadius: 22)
                .fill(color.gradient)
                .frame(width: 220, height: 112)
                .overlay(alignment: .bottomLeading) {
                    Text(declaration == "@PulseTarget" ? "Visible" : "Hidden")
                        .font(.headline)
                        .padding(18)
                }
                .pulseTarget(target)
                .frame(maxWidth: .infinity, minHeight: 140, alignment: .leading)
        }
    }

    private func playExamples() {
        Timeline {
            parallel {
                Pulse(target: visibleTarget) {
                    visibleChange
                }

                Pulse(target: hiddenTarget) {
                    hiddenEntrance
                }
            }
        }
        .play()
    }
}

#Preview {
    NavigationStack {
        PulseTargetInitialStateView()
    }
}
