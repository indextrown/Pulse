//
//  TimelinePreviewView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/10/26.
//

import SwiftUI
import Pulse

@MainActor
struct TimelinePreviewView: View {
    enum PlaybackStyle {
        case serial
        case parallelWithDelay
    }

    @PulseTarget(.hidden) private var titleTarget
    @PulseTarget(.hidden) private var cardTarget
    @PulseTarget(.hidden) private var actionTarget
    @PulseTarget(.hidden) private var firstItemTarget
    @PulseTarget(.hidden) private var secondItemTarget
    @PulseTarget(.hidden) private var thirdItemTarget

    private let playbackStyle: PlaybackStyle

    init(playbackStyle: PlaybackStyle = .serial) {
        self.playbackStyle = playbackStyle
    }

    private let titleEntrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .translateY(from: 16, to: 0)
        ],
        easing: .bezier(.out),
        duration: 0.20
    )

    private let cardEntrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .scale(from: 0.9, to: 1)
        ],
        easing: .spring(.basic)
    )

    private let actionEntrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .translateX(from: 24, to: 0)
        ],
        easing: .spring(.small)
    )

    private let itemEntrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .translateY(from: 14, to: 0)
        ],
        easing: .bezier(.out),
        duration: 0.22
    )

    var body: some View {
        PreviewCanvas {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Timeline Playback")
                            .font(.title2.bold())

                        Text("Serial, Parallel, Stagger를 하나의 시간표로 재생합니다.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .pulseTarget(titleTarget)

                    HStack(spacing: 14) {
                        previewCard
                            .pulseTarget(cardTarget)

                        actionCard
                            .pulseTarget(actionTarget)
                    }

                    VStack(spacing: 12) {
                        itemRow(title: "First", color: .cyan)
                            .pulseTarget(firstItemTarget)

                        itemRow(title: "Second", color: .blue)
                            .pulseTarget(secondItemTarget)

                        itemRow(title: "Third", color: .purple)
                            .pulseTarget(thirdItemTarget)
                    }
                }
                .foregroundStyle(.white)
                .padding(24)
            }
        }
        .navigationTitle("Timeline Preview")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Replay") {
                    playTimeline()
                }
            }
        }
        .onAppear {
            playTimeline()
        }
    }

    private var previewCard: some View {
        RoundedRectangle(cornerRadius: 22)
            .fill(Color.blue.gradient)
            .frame(height: 150)
            .overlay(alignment: .bottomLeading) {
                Text("Parallel")
                    .font(.headline)
                    .padding(18)
            }
    }

    private var actionCard: some View {
        RoundedRectangle(cornerRadius: 22)
            .fill(Color.purple.gradient)
            .frame(width: 110, height: 150)
            .overlay {
                Image(systemName: "sparkles")
                    .font(.largeTitle)
            }
    }

    private func itemRow(title: String, color: Color) -> some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 12)
                .fill(color.gradient)
                .frame(width: 44, height: 44)

            Text(title)
                .font(.headline)

            Spacer()

            Text("Stagger")
                .font(.caption.monospaced())
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(14)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
    }

    private func playTimeline() {
        switch playbackStyle {
        case .serial:
            playSerialTimeline()
        case .parallelWithDelay:
            playParallelTimeline()
        }
    }

    private func playSerialTimeline() {
        Timeline {
            serial {
                Pulse(target: titleTarget) {
                    titleEntrance
                }

                parallel {
                    Pulse(target: cardTarget) {
                        cardEntrance
                    }

                    Pulse(target: actionTarget) {
                        actionEntrance
                    }
                }

                stagger(interval: 0.1) {
                    Pulse(target: firstItemTarget) {
                        itemEntrance
                    }

                    Pulse(target: secondItemTarget) {
                        itemEntrance
                    }

                    Pulse(target: thirdItemTarget) {
                        itemEntrance
                    }
                }
            }
        }
        .play()
    }

    private func playParallelTimeline() {
        Timeline {
            parallel {
                Pulse(target: titleTarget) {
                    titleEntrance
                }

                Pulse(target: cardTarget) {
                    delayed(cardEntrance, by: 0.08)
                }

                Pulse(target: actionTarget) {
                    delayed(actionEntrance, by: 0.12)
                }

                stagger(interval: 0.1) {
                    Pulse(target: firstItemTarget) {
                        delayed(itemEntrance, by: 0.18)
                    }

                    Pulse(target: secondItemTarget) {
                        delayed(itemEntrance, by: 0.18)
                    }

                    Pulse(target: thirdItemTarget) {
                        delayed(itemEntrance, by: 0.18)
                    }
                }
            }
        }
        .play()
    }

    private func delayed(_ motion: Motion, by delay: TimeInterval) -> Motion {
        Motion(
            properties: motion.properties,
            easing: motion.easing,
            duration: motion.duration,
            delay: delay
        )
    }
}
