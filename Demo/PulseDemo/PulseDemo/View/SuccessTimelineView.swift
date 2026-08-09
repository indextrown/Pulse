//
//  SuccessTimelineView.swift
//  PulseDemo
//
//  Created by 김동현 on 8/10/26.
//

import SwiftUI
import Pulse

@MainActor
struct SuccessTimelineView: View {
    enum PlaybackStyle {
        case serial
        case parallelWithDelay
    }

    @PulseTarget(.hidden) private var iconTarget
    @PulseTarget(.hidden) private var titleTarget
    @PulseTarget(.hidden) private var messageTarget
    @PulseTarget(.hidden) private var recipientTarget
    @PulseTarget(.hidden) private var amountTarget
    @PulseTarget(.hidden) private var accountTarget
    @PulseTarget(.hidden) private var buttonTarget

    private let playbackStyle: PlaybackStyle

    init(playbackStyle: PlaybackStyle = .serial) {
        self.playbackStyle = playbackStyle
    }

    private let iconEntrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .scale(from: 0.65, to: 1)
        ],
        easing: .spring(.large)
    )

    private let textEntrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .translateY(from: 12, to: 0)
        ],
        easing: .bezier(.out),
        duration: 0.25
    )

    private let detailEntrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .translateY(from: 14, to: 0)
        ],
        easing: .bezier(.out),
        duration: 0.2
    )

    private let buttonEntrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .scale(from: 0.96, to: 1)
        ],
        easing: .spring(.basic)
    )

    var body: some View {
        PreviewCanvas {
            ScrollView {
                VStack(spacing: 28) {
                    successIcon
                        .pulseTarget(iconTarget)
                        .frame(width: 136, height: 136)

                    VStack(spacing: 10) {
                        Text("송금했어요")
                            .font(.title.bold())
                            .pulseTarget(titleTarget)

                        Text("김민수님에게 송금을 완료했습니다.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.65))
                            .pulseTarget(messageTarget)
                    }

                    VStack(spacing: 10) {
                        detailRow(title: "받는 분", value: "김민수")
                            .pulseTarget(recipientTarget)

                        detailRow(title: "보낸 금액", value: "48,000원")
                            .pulseTarget(amountTarget)

                        detailRow(title: "출금 계좌", value: "Pulse Bank · 1234")
                            .pulseTarget(accountTarget)
                    }

                    Button("확인") {}
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18))
                        .buttonStyle(.plain)
                        .pulseTarget(buttonTarget)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 36)
            }
        }
        .navigationTitle("Success Timeline")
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

    private var successIcon: some View {
        Circle()
            .fill(Color.green.gradient)
            .frame(width: 88, height: 88)
            .overlay {
                Image(systemName: "checkmark")
                    .font(.system(size: 34, weight: .bold))
            }
            .shadow(color: .green.opacity(0.35), radius: 24)
    }

    private func detailRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.white.opacity(0.6))

            Spacer()

            Text(value)
                .fontWeight(.semibold)
        }
        .padding(18)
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
                Pulse(target: iconTarget) {
                    iconEntrance
                }

                parallel {
                    Pulse(target: titleTarget) {
                        textEntrance
                    }

                    Pulse(target: messageTarget) {
                        textEntrance
                    }
                }

                stagger(interval: 0.08) {
                    Pulse(target: recipientTarget) {
                        detailEntrance
                    }

                    Pulse(target: amountTarget) {
                        detailEntrance
                    }

                    Pulse(target: accountTarget) {
                        detailEntrance
                    }
                }

                Pulse(target: buttonTarget) {
                    buttonEntrance
                }
            }
        }
        .play()
    }

    private func playParallelTimeline() {
        Timeline {
            parallel {
                Pulse(target: iconTarget) {
                    iconEntrance
                }

                Pulse(target: titleTarget) {
                    delayed(textEntrance, by: 0.14)
                }

                Pulse(target: messageTarget) {
                    delayed(textEntrance, by: 0.14)
                }

                stagger(interval: 0.08) {
                    Pulse(target: recipientTarget) {
                        delayed(detailEntrance, by: 0.28)
                    }

                    Pulse(target: amountTarget) {
                        delayed(detailEntrance, by: 0.28)
                    }

                    Pulse(target: accountTarget) {
                        delayed(detailEntrance, by: 0.28)
                    }
                }

                Pulse(target: buttonTarget) {
                    delayed(buttonEntrance, by: 0.44)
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

#Preview {
    NavigationStack {
        SuccessTimelineView()
    }
}
