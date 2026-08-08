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
    @StateObject private var player = PulsePlayer()
    @StateObject private var target = PulseTarget(id: TargetID("hero-card"))

    private let pulse = Pulse(
        target: TargetID("hero-card"),
        motions: [
            Motion(
                properties: [
                    .opacity(from: 0, to: 1),
                    .scale(from: 0.92, to: 1.05),
                    .translateY(from: 28, to: 0)
                ],
                easing: .bezier(.out),
                duration: 0.35,
                delay: 0.1
            ),
            Motion(
                properties: [.scale(from: 1.05, to: 1)],
                easing: .spring(.basic)
            )
        ]
    )

    var body: some View {
        PreviewCanvas {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pulse Schedule")
                        .font(.title2.bold())
                        .foregroundStyle(.white)

                    Text("hero-card의 두 Motion을 선언한 순서대로 재생합니다.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                }

                RoundedRectangle(cornerRadius: 28)
                    .fill(.blue.gradient)
                    .frame(width: 220, height: 144)
                    .overlay(alignment: .bottomLeading) {
                        Text("hero-card")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding(20)
                    }
                    .motionValues(target.values)
                    .frame(maxWidth: .infinity, minHeight: 220)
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

    private func playPulse() {
        try? player.play(pulse, on: target)
    }
}
