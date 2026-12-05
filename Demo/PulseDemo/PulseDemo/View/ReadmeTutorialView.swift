//
//  ReadmeTutorialView.swift
//  PulseDemo
//

import SwiftUI
import Pulse

/// README의 "첫 애니메이션 만들기"와 "`Motion`으로 변화 설명하기" 예제를 그대로 재생합니다.
///
/// README의 GIF는 이 화면을 녹화해 만듭니다. README 예제 코드를 바꾸면 이 화면도 함께 바꿔요.
@MainActor
struct ReadmeTutorialView: View {
    @State private var likeCount = 0
    @State private var motionReplay = 0

    /// README "`Motion`으로 변화 설명하기"의 `entrance`예요.
    private let entrance = Motion(
        properties: [
            .opacity(from: 0, to: 1),
            .translateY(from: 16, to: 0)
        ],
        easing: .spring(.basic),
        delay: 0.1
    )

    var body: some View {
        PreviewCanvas {
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    likeSection
                    motionSection
                }
                .foregroundStyle(.white)
                .padding(24)
            }
        }
        .navigationTitle("README Tutorial")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    // MARK: - 첫 애니메이션 만들기

    private var likeSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("첫 애니메이션 만들기")
                .font(.title3.bold())

            VStack(spacing: 14) {
                Button {
                    likeCount += 1
                } label: {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 72))
                        .foregroundStyle(.pink.gradient)
                        .pulse(trigger: likeCount) {
                            Motion(properties: [.scale(from: 1, to: 1.3)], easing: .bezier(.out), duration: 0.12)
                            Motion(properties: [.scale(from: 1.3, to: 1)], easing: .spring(.medium))
                        }
                }
                .accessibilityLabel("좋아요")

                Text("likeCount = \(likeCount)")
                    .font(.subheadline.monospaced())
                    .foregroundStyle(.white.opacity(0.7))
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .background(.white.opacity(0.06), in: .rect(cornerRadius: 24))
        }
    }

    // MARK: - Motion으로 변화 설명하기

    private var motionSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Motion으로 변화 설명하기")
                    .font(.title3.bold())

                Spacer()

                Button("재생") {
                    motionReplay += 1
                }
                .buttonStyle(.bordered)
            }

            RoundedRectangle(cornerRadius: 20)
                .fill(.indigo.gradient)
                .frame(height: 88)
                .overlay {
                    VStack(spacing: 4) {
                        Text("entrance")
                            .font(.headline.monospaced())
                        Text("opacity 0→1 · translateY 16→0")
                            .font(.caption.monospaced())
                            .opacity(0.8)
                    }
                }
                .pulse(trigger: motionReplay) {
                    entrance
                }

            HStack(spacing: 10) {
                propertyTile(".opacity", color: .blue, property: .opacity(from: 0, to: 1))
                propertyTile(".scale", color: .purple, property: .scale(from: 0.4, to: 1))
                propertyTile(".translateX", color: .cyan, property: .translateX(from: -28, to: 0))
                propertyTile(".translateY", color: .teal, property: .translateY(from: 28, to: 0))
                propertyTile(".rotation", color: .orange, property: .rotation(from: -180, to: 0))
            }
        }
    }

    private func propertyTile(_ label: String, color: Color, property: MotionProperty) -> some View {
        VStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 12)
                .fill(color.gradient)
                .aspectRatio(1, contentMode: .fit)
                .pulse(trigger: motionReplay) {
                    Motion(properties: [property], easing: .spring(.basic))
                }

            Text(label)
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    NavigationStack {
        ReadmeTutorialView()
    }
}
