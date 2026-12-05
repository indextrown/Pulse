//
//  PulsePreviewView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/8/26.
//

import SwiftUI
import Pulse

@MainActor
struct PulsePreviewView: View {
    @PulseTarget(.hidden) private var cardTarget

    /// 이름을 붙인 Target은 같은 이름의 `TargetID`로 만든 Pulse나 Pulse Spec으로도 재생됩니다.
    @PulseTarget("hero-card", .hidden) private var namedTarget

    /// `.pulse(trigger:)`는 Target 선언 없이 이 값이 바뀔 때 다시 재생합니다.
    @State private var replayCount = 0

    private let entrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .scale(from: 0.92, to: 1.05),
            .translateY(from: 28, to: 0)
        ],
        easing: .bezier(.out),
        duration: 0.35,
        delay: 0.1
    )

    private let settle = Motion(
        properties: [.scale(from: 1.05, to: 1)],
        easing: .spring(.basic)
    )

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Target")
                        .font(.title2.bold())
                        .foregroundStyle(.white)

                    Text("Target 없이, Target에 직접, 이름으로 같은 Motion을 재생합니다.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                }

                preview(title: ".pulse(trigger:) · Target 없음") {
                    card(color: .pink)
                        .pulse(trigger: replayCount, playsOnAppear: true) {
                            entrance
                            settle
                        }
                }

                targetPreview(
                    title: "@PulseTarget · card.play { }",
                    target: cardTarget,
                    color: .purple
                )

                targetPreview(
                    title: "@PulseTarget(\"hero-card\") · TargetID",
                    target: namedTarget,
                    color: .blue
                )
            }
            .padding(28)
        }
        .navigationTitle("Pulse Preview")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Replay") {
                    playPulse()
                    replayCount += 1
                }
            }
        }
        .onAppear {
            playPulse()
        }
    }

    private func targetPreview(
        title: String,
        target: PulseTarget,
        color: Color
    ) -> some View {
        preview(title: title) {
            card(color: color)
                .pulseTarget(target)
        }
    }

    private func preview(
        title: String,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.caption.monospaced())
                .foregroundStyle(.white.opacity(0.7))

            content()
                .frame(maxWidth: .infinity, minHeight: 150)
        }
    }

    private func card(color: Color) -> some View {
        RoundedRectangle(cornerRadius: 24)
            .fill(color.gradient)
            .frame(width: 220, height: 112)
            .overlay(alignment: .bottomLeading) {
                Text("hero-card")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(18)
            }
    }

    private func playPulse() {
        cardTarget.play {
            entrance
            settle
        }

        Pulse(target: TargetID("hero-card")) {
            entrance
            settle
        }
        .play()
    }
}
