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
    @State private var explicitTarget = PulseTarget(
        id: TargetID("explicit-hero-card")
    )

    @PulseTarget(id: TargetID("managed-hero-card"))
    private var managedTarget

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
                    Text("Pulse Schedule")
                        .font(.title2.bold())
                        .foregroundStyle(.white)

                    Text("두 Target 선언 방식에 같은 Motion을 재생합니다.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                }

                targetPreview(
                    title: "@State + PulseTarget()",
                    target: explicitTarget,
                    color: .blue
                )

                targetPreview(
                    title: "@PulseTarget",
                    target: managedTarget,
                    color: .purple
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
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.caption.monospaced())
                .foregroundStyle(.white.opacity(0.7))

            RoundedRectangle(cornerRadius: 24)
                .fill(color.gradient)
                .frame(width: 220, height: 112)
                .overlay(alignment: .bottomLeading) {
                    Text("hero-card")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(18)
                }
                .pulseTarget(target)
                .frame(maxWidth: .infinity, minHeight: 150)
        }
    }

    private func playPulse() {
        playPulse(on: explicitTarget)
        playPulse(on: managedTarget)
    }

    private func playPulse(on target: PulseTarget) {
        try? Pulse(target: target) {
            entrance
            settle
        }
        .play()
    }
}
